//! Beats in what the computer is playing, so the lyrics can move with the music. The sound is looked
//! at and thrown away: nothing is recorded, kept or sent.

mod detector;
#[cfg(windows)]
mod capture;

pub use detector::BeatDetector;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

/// Listening goes on until this is dropped.
pub struct Listener {
    stop: Arc<AtomicBool>,
}

impl Drop for Listener {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
    }
}

/// Calls `beat` as each beat is heard on the default speakers. Does nothing away from Windows.
pub fn listen(beat: impl Fn() + Send + 'static) -> Listener {
    let stop = Arc::new(AtomicBool::new(false));
    #[cfg(windows)]
    {
        let stop = stop.clone();
        std::thread::spawn(move || capture::run(&stop, &beat));
    }
    #[cfg(not(windows))]
    let _ = beat;
    Listener { stop }
}
