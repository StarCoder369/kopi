//! Windows hands back what is going to the speakers ("loopback"); each piece is searched for a beat.

use crate::BeatDetector;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;
use windows::core::Result;
use windows::Win32::Media::Audio::{
    eConsole, eRender, IAudioCaptureClient, IAudioClient, IMMDeviceEnumerator, MMDeviceEnumerator,
    AUDCLNT_BUFFERFLAGS_SILENT, AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_LOOPBACK, WAVEFORMATEX,
};
use windows::Win32::System::Com::{
    CoCreateInstance, CoInitializeEx, CoTaskMemFree, CoUninitialize, CLSCTX_ALL, COINIT_MULTITHREADED,
};

/// A second of room for sound, in the tenths of a microsecond Windows counts.
const BUFFER: i64 = 10_000_000;
/// How often new sound is collected.
const PAUSE: Duration = Duration::from_millis(10);
/// The speakers are listened to afresh this often, so a change of default device is noticed.
const AGAIN: u32 = 1000;

pub fn run(stop: &AtomicBool, beat: &dyn Fn()) {
    // SAFETY: this thread starts COM for itself and ends it before finishing; the objects made in
    // between are dropped inside `session`.
    unsafe {
        if CoInitializeEx(None, COINIT_MULTITHREADED).is_err() {
            return;
        }
        while !stop.load(Ordering::Relaxed) {
            if session(stop, beat).is_err() {
                // No speakers, or they were unplugged. Tried again shortly.
                std::thread::sleep(Duration::from_secs(2));
            }
        }
        CoUninitialize();
    }
}

/// The layout of the sound Windows mixes for the speakers.
struct Layout {
    channels: usize,
    rate: u32,
    bits: u16,
}

unsafe fn session(stop: &AtomicBool, beat: &dyn Fn()) -> Result<()> {
    let devices: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
    let speakers = devices.GetDefaultAudioEndpoint(eRender, eConsole)?;
    let client: IAudioClient = speakers.Activate(CLSCTX_ALL, None)?;
    let format = client.GetMixFormat()?;
    // The structure is packed, so it is copied out rather than borrowed.
    let copy: WAVEFORMATEX = std::ptr::read_unaligned(format);
    let layout = Layout {
        channels: usize::from(copy.nChannels).max(1),
        rate: copy.nSamplesPerSec,
        bits: copy.wBitsPerSample,
    };
    let ready = client.Initialize(AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_LOOPBACK, BUFFER, 0, format, None);
    CoTaskMemFree(Some(format as *const _));
    ready?;
    // Shared mixing is 32-bit floating point or 16-bit whole numbers; anything else is left alone.
    if layout.bits != 32 && layout.bits != 16 {
        return Err(windows::core::Error::empty());
    }
    let capture: IAudioCaptureClient = client.GetService()?;
    let mut detector = BeatDetector::new(f64::from(layout.rate));
    client.Start()?;
    let outcome = collect(stop, beat, &capture, &layout, &mut detector);
    let _ = client.Stop();
    outcome
}

unsafe fn collect(
    stop: &AtomicBool,
    beat: &dyn Fn(),
    capture: &IAudioCaptureClient,
    layout: &Layout,
    detector: &mut BeatDetector,
) -> Result<()> {
    // Quiet speakers send nothing, so time is counted in turns of the loop.
    for _ in 0..AGAIN {
        if stop.load(Ordering::Relaxed) {
            break;
        }
        std::thread::sleep(PAUSE);
        while capture.GetNextPacketSize()? > 0 {
            let mut data = std::ptr::null_mut();
            let (mut frames, mut flags) = (0u32, 0u32);
            capture.GetBuffer(&mut data, &mut frames, &mut flags, None, None)?;
            let silent = flags & AUDCLNT_BUFFERFLAGS_SILENT.0 as u32 != 0;
            let count = frames as usize;
            // The first channel is enough to find a drum.
            let hit = if silent || data.is_null() {
                detector.process(std::iter::repeat(0.0).take(count))
            } else if layout.bits == 32 {
                let samples = data as *const f32;
                detector.process((0..count).map(|i| std::ptr::read_unaligned(samples.add(i * layout.channels))))
            } else {
                let samples = data as *const i16;
                detector.process(
                    (0..count).map(|i| f32::from(std::ptr::read_unaligned(samples.add(i * layout.channels))) / 32768.0),
                )
            };
            capture.ReleaseBuffer(frames)?;
            if hit {
                beat();
            }
        }
    }
    Ok(())
}
