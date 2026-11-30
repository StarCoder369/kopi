//! The icon of an installed player, read from this PC while kopi runs. Nothing is bundled with kopi.
//!
//! A picture is either a file Windows hands over (such as PNG), or "RGBA", the width and height as
//! four bytes each (low byte first), then the pixels.

/// The program file to look for when the player did not come from the Store.
pub fn program(player: &str) -> Option<&'static str> {
    match player {
        "Spotify" => Some("Spotify.exe"),
        "Apple Music" => Some("AppleMusic.exe"),
        _ => None,
    }
}

/// Windows gives icons blue first, and old ones with no see-through values at all.
pub fn picture(width: u32, height: u32, mut pixels: Vec<u8>) -> Vec<u8> {
    let blank = pixels.chunks_exact(4).all(|pixel| pixel[3] == 0);
    for pixel in pixels.chunks_exact_mut(4) {
        pixel.swap(0, 2);
        if blank {
            pixel[3] = 255;
        }
    }
    let mut bytes = b"RGBA".to_vec();
    bytes.extend(width.to_le_bytes());
    bytes.extend(height.to_le_bytes());
    bytes.extend(pixels);
    bytes
}

#[cfg(windows)]
pub use system::read;

/// Empty away from Windows.
#[cfg(not(windows))]
pub fn read(_player: &str) -> Vec<u8> {
    Vec::new()
}

#[cfg(windows)]
mod system {
    use super::{picture, program};
    use crate::player_name;
    use windows::core::{Result, HSTRING, PCWSTR, PWSTR};
    use windows::ApplicationModel::AppInfo;
    use windows::Foundation::Size;
    use windows::Media::Control::GlobalSystemMediaTransportControlsSessionManager as Manager;
    use windows::Storage::Streams::DataReader;
    use windows::Win32::Foundation::CloseHandle;
    use windows::Win32::Graphics::Gdi::{
        DeleteObject, GetDC, GetDIBits, GetObjectW, ReleaseDC, BITMAP, BITMAPINFO, BITMAPINFOHEADER, BI_RGB,
        DIB_RGB_COLORS,
    };
    use windows::Win32::Storage::FileSystem::FILE_FLAGS_AND_ATTRIBUTES;
    use windows::Win32::System::Diagnostics::ToolHelp::{
        CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W, TH32CS_SNAPPROCESS,
    };
    use windows::Win32::System::Threading::{
        OpenProcess, QueryFullProcessImageNameW, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
    };
    use windows::Win32::UI::Shell::{SHGetFileInfoW, SHFILEINFOW, SHGFI_ICON, SHGFI_LARGEICON};
    use windows::Win32::UI::WindowsAndMessaging::{DestroyIcon, GetIconInfo, HICON, ICONINFO};

    /// An icon larger than this on a side, or a logo file larger than this, is not read.
    const LARGEST_SIDE: i32 = 512;
    const LARGEST_FILE: u64 = 2 * 1024 * 1024;

    /// The player's icon, or nothing when it cannot be had.
    pub fn read(player: &str) -> Vec<u8> {
        from_store(player)
            .ok()
            .filter(|bytes| !bytes.is_empty())
            // SAFETY: it only reads the list of processes and one icon, and frees what it opens.
            .or_else(|| unsafe { from_program(program(player)?) })
            .unwrap_or_default()
    }

    /// A Store app tells Windows its logo.
    fn from_store(player: &str) -> Result<Vec<u8>> {
        let sessions = Manager::RequestAsync()?.get()?.GetSessions()?;
        for index in 0..sessions.Size()? {
            let id: HSTRING = sessions.GetAt(index)?.SourceAppUserModelId()?;
            if player_name(&id.to_string()) != Some(player) {
                continue;
            }
            let logo = AppInfo::GetFromAppUserModelId(&id)?
                .DisplayInfo()?
                .GetLogo(Size { Width: 64.0, Height: 64.0 })?;
            let stream = logo.OpenReadAsync()?.get()?;
            let size = stream.Size()?;
            if size == 0 || size > LARGEST_FILE {
                break;
            }
            let reader = DataReader::CreateDataReader(&stream.GetInputStreamAt(0)?)?;
            let loaded = reader.LoadAsync(size as u32)?.get()?;
            let mut bytes = vec![0; loaded as usize];
            reader.ReadBytes(&mut bytes)?;
            return Ok(bytes);
        }
        Ok(Vec::new())
    }

    /// Any other player is found among the running programs, and its file asked for its icon.
    unsafe fn from_program(name: &str) -> Option<Vec<u8>> {
        let path = running(name)?;
        let mut info = SHFILEINFOW::default();
        let got = SHGetFileInfoW(
            PCWSTR(path.as_ptr()),
            FILE_FLAGS_AND_ATTRIBUTES(0),
            Some(&mut info),
            std::mem::size_of::<SHFILEINFOW>() as u32,
            SHGFI_ICON | SHGFI_LARGEICON,
        );
        if got == 0 || info.hIcon.is_invalid() {
            return None;
        }
        let found = pixels(info.hIcon);
        let _ = DestroyIcon(info.hIcon);
        found
    }

    /// The full path, ending in a zero, of a running program with this file name.
    unsafe fn running(name: &str) -> Option<Vec<u16>> {
        let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0).ok()?;
        let mut entry = PROCESSENTRY32W { dwSize: std::mem::size_of::<PROCESSENTRY32W>() as u32, ..Default::default() };
        let mut more = Process32FirstW(snapshot, &mut entry).is_ok();
        let mut found = None;
        while more && found.is_none() {
            let end = entry.szExeFile.iter().position(|&unit| unit == 0).unwrap_or(entry.szExeFile.len());
            if String::from_utf16_lossy(&entry.szExeFile[..end]).eq_ignore_ascii_case(name) {
                found = path_of(entry.th32ProcessID);
            }
            more = Process32NextW(snapshot, &mut entry).is_ok();
        }
        let _ = CloseHandle(snapshot);
        found
    }

    unsafe fn path_of(process: u32) -> Option<Vec<u16>> {
        let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, process).ok()?;
        let mut path = vec![0u16; 1024];
        let mut length = path.len() as u32;
        let asked = QueryFullProcessImageNameW(handle, PROCESS_NAME_WIN32, PWSTR(path.as_mut_ptr()), &mut length);
        let _ = CloseHandle(handle);
        asked.ok()?;
        path.truncate(length as usize);
        path.push(0);
        Some(path)
    }

    unsafe fn pixels(icon: HICON) -> Option<Vec<u8>> {
        let mut parts = ICONINFO::default();
        GetIconInfo(icon, &mut parts).ok()?;
        let mut shape = BITMAP::default();
        let read = GetObjectW(
            parts.hbmColor,
            std::mem::size_of::<BITMAP>() as i32,
            Some(&mut shape as *mut BITMAP as *mut _),
        );
        let (width, height) = (shape.bmWidth, shape.bmHeight);
        let mut result = None;
        if read != 0 && (1..=LARGEST_SIDE).contains(&width) && (1..=LARGEST_SIDE).contains(&height) {
            let mut wanted = BITMAPINFO::default();
            wanted.bmiHeader = BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: width,
                // Negative: the top row comes first.
                biHeight: -height,
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            };
            let mut bytes = vec![0u8; (width * height * 4) as usize];
            let screen = GetDC(None);
            let lines = GetDIBits(
                screen,
                parts.hbmColor,
                0,
                height as u32,
                Some(bytes.as_mut_ptr() as *mut _),
                &mut wanted,
                DIB_RGB_COLORS,
            );
            ReleaseDC(None, screen);
            if lines == height {
                result = Some(picture(width as u32, height as u32, bytes));
            }
        }
        let _ = DeleteObject(parts.hbmColor);
        let _ = DeleteObject(parts.hbmMask);
        result
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn icons_are_turned_red_first_and_made_solid_when_blank() {
        let old = picture(1, 1, vec![10, 20, 30, 0]);
        assert_eq!(&old[..4], b"RGBA");
        assert_eq!(&old[12..], [30, 20, 10, 255]);
        assert_eq!(&picture(2, 1, vec![1, 2, 3, 0, 4, 5, 6, 128])[12..], [3, 2, 1, 0, 6, 5, 4, 128]);
        assert_eq!(program("Spotify"), Some("Spotify.exe"));
        assert_eq!(program("other"), None);
    }
}
