//! What Spotify or Apple Music is playing, read from the Windows media controls. No account or key is
//! needed: it is the same information the volume pop-up shows.

use serde::Serialize;

pub mod deezer;
pub mod icon;
pub mod netease;
pub mod update;
mod web;

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Track {
    pub player: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    /// Seconds.
    pub duration: f64,
    /// Seconds into the song at the moment of asking.
    pub position: f64,
    pub playing: bool,
}

/// One program in the Windows media controls, as seen when looking for a problem. No song names.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Seen {
    /// The name Windows gives the program.
    pub app: String,
    /// The player kopi takes it for, if any.
    pub player: Option<String>,
    pub playing: bool,
    /// Whether it names a song.
    pub titled: bool,
    /// What went wrong while reading it. Empty when nothing did.
    pub problem: String,
}

/// The player's name, for the two players kopi follows. Browsers and video apps are ignored.
pub fn player_name(app: &str) -> Option<&'static str> {
    let app = app.to_lowercase();
    if app.contains("spotify") {
        Some("Spotify")
    } else if app.contains("applemusic") || app.contains("apple.music") {
        Some("Apple Music")
    } else {
        None
    }
}

/// Apple Music on Windows puts "Artist — Album" in the artist field.
pub fn split_artist(artist: &str, album: &str) -> (String, String) {
    match artist.split_once(" \u{2014} ") {
        Some((name, rest)) if album.is_empty() => (name.to_string(), rest.to_string()),
        Some((name, _)) => (name.to_string(), album.to_string()),
        None => (artist.to_string(), album.to_string()),
    }
}

/// The position now, given a report made `age` seconds ago.
pub fn advanced(position: f64, age: f64, playing: bool, duration: f64) -> f64 {
    // A report with no sensible age is taken as it is.
    let moved = if playing && (0.0..3600.0).contains(&age) { age } else { 0.0 };
    let now = position + moved;
    if duration > 0.0 { now.min(duration) } else { now }
}

#[cfg(windows)]
pub fn now_playing() -> Result<Option<Track>, String> {
    system::read().map_err(|error| error.message())
}

#[cfg(not(windows))]
pub fn now_playing() -> Result<Option<Track>, String> {
    Ok(None)
}

/// Everything in the Windows media controls, including programs kopi ignores.
#[cfg(windows)]
pub fn seen() -> Result<Vec<Seen>, String> {
    system::seen().map_err(|error| error.message())
}

#[cfg(not(windows))]
pub fn seen() -> Result<Vec<Seen>, String> {
    Ok(Vec::new())
}

/// The album cover of the song with this title, as picture bytes. Empty when there is none.
#[cfg(windows)]
pub fn cover(title: &str) -> Result<Vec<u8>, String> {
    system::cover(title).map_err(|error| error.message())
}

#[cfg(not(windows))]
pub fn cover(_title: &str) -> Result<Vec<u8>, String> {
    Ok(Vec::new())
}

/// Presses play or pause, or skips, on the player kopi is following.
#[cfg(windows)]
pub fn control(action: &str) -> Result<(), String> {
    system::control(action).map_err(|error| error.message())
}

#[cfg(not(windows))]
pub fn control(_action: &str) -> Result<(), String> {
    Ok(())
}

#[cfg(windows)]
mod system {
    use super::{advanced, player_name, split_artist, Seen, Track};
    use std::time::{SystemTime, UNIX_EPOCH};
    use windows::core::Result;
    use windows::Media::Control::{
        GlobalSystemMediaTransportControlsSession as Session,
        GlobalSystemMediaTransportControlsSessionManager as Manager,
        GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
    };
    use windows::Storage::Streams::DataReader;

    /// A cover larger than this is not read.
    const LARGEST_COVER: u64 = 8 * 1024 * 1024;

    pub fn control(action: &str) -> Result<()> {
        let sessions = Manager::RequestAsync()?.get()?.GetSessions()?;
        let mut chosen = None;
        for index in 0..sessions.Size()? {
            let session = sessions.GetAt(index)?;
            if player_name(&session.SourceAppUserModelId()?.to_string()).is_none() {
                continue;
            }
            // A playing player wins over a paused one.
            let playing = session.GetPlaybackInfo()?.PlaybackStatus()? == Status::Playing;
            if playing || chosen.is_none() {
                chosen = Some(session);
            }
            if playing {
                break;
            }
        }
        let Some(session) = chosen else { return Ok(()) };
        match action {
            "toggle" => session.TryTogglePlayPauseAsync()?.get()?,
            "next" => session.TrySkipNextAsync()?.get()?,
            "previous" => session.TrySkipPreviousAsync()?.get()?,
            "restart" => session.TryChangePlaybackPositionAsync(0)?.get()?,
            _ => false,
        };
        Ok(())
    }

    pub fn cover(title: &str) -> Result<Vec<u8>> {
        let sessions = Manager::RequestAsync()?.get()?.GetSessions()?;
        for index in 0..sessions.Size()? {
            let session = sessions.GetAt(index)?;
            if player_name(&session.SourceAppUserModelId()?.to_string()).is_none() {
                continue;
            }
            let media = session.TryGetMediaPropertiesAsync()?.get()?;
            if media.Title()?.to_string() != title {
                continue;
            }
            let stream = media.Thumbnail()?.OpenReadAsync()?.get()?;
            let size = stream.Size()?;
            if size == 0 || size > LARGEST_COVER {
                continue;
            }
            let reader = DataReader::CreateDataReader(&stream.GetInputStreamAt(0)?)?;
            let loaded = reader.LoadAsync(size as u32)?.get()?;
            let mut bytes = vec![0; loaded as usize];
            reader.ReadBytes(&mut bytes)?;
            return Ok(bytes);
        }
        Ok(Vec::new())
    }

    /// Windows counts time in tenths of a microsecond.
    const TICKS: f64 = 10_000_000.0;
    /// Ticks from 1601, where Windows starts counting, to 1970.
    const TO_1970: i64 = 116_444_736_000_000_000;

    pub fn read() -> Result<Option<Track>> {
        let sessions = Manager::RequestAsync()?.get()?.GetSessions()?;
        let (mut paused, mut problem) = (None, None);
        for index in 0..sessions.Size()? {
            // One program that cannot be read must not hide the others.
            match sessions.GetAt(index).and_then(|session| track(&session)) {
                // A playing player wins over a paused one.
                Ok(Some(track)) if track.playing => return Ok(Some(track)),
                Ok(Some(track)) => paused = paused.or(Some(track)),
                Ok(None) => {}
                Err(error) => problem = Some(error),
            }
        }
        match (paused, problem) {
            (None, Some(error)) => Err(error),
            (paused, _) => Ok(paused),
        }
    }

    /// The song in one program's session, when it is a music player that names one.
    fn track(session: &Session) -> Result<Option<Track>> {
        let Some(player) = player_name(&session.SourceAppUserModelId()?.to_string()) else { return Ok(None) };
        let playing = session.GetPlaybackInfo()?.PlaybackStatus()? == Status::Playing;
        let media = session.TryGetMediaPropertiesAsync()?.get()?;
        let title = media.Title()?.to_string();
        if title.is_empty() {
            return Ok(None);
        }
        let (artist, album) = split_artist(&media.Artist()?.to_string(), &media.AlbumTitle()?.to_string());
        let timeline = session.GetTimelineProperties()?;
        let duration = timeline.EndTime()?.Duration as f64 / TICKS;
        let reported = timeline.Position()?.Duration as f64 / TICKS;
        let since = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default();
        let now = TO_1970 + (since.as_nanos() / 100) as i64;
        let age = (now - timeline.LastUpdatedTime()?.UniversalTime) as f64 / TICKS;
        Ok(Some(Track {
            player: player.to_string(),
            title,
            artist,
            album,
            duration,
            position: advanced(reported, age, playing, duration),
            playing,
        }))
    }

    pub fn seen() -> Result<Vec<Seen>> {
        let sessions = Manager::RequestAsync()?.get()?.GetSessions()?;
        let mut list = Vec::new();
        for index in 0..sessions.Size()? {
            let mut one = Seen {
                app: String::new(),
                player: None,
                playing: false,
                titled: false,
                problem: String::new(),
            };
            let looked = (|| -> Result<()> {
                let session = sessions.GetAt(index)?;
                one.app = session.SourceAppUserModelId()?.to_string();
                one.player = player_name(&one.app).map(str::to_string);
                one.playing = session.GetPlaybackInfo()?.PlaybackStatus()? == Status::Playing;
                one.titled = !session.TryGetMediaPropertiesAsync()?.get()?.Title()?.is_empty();
                // The last thing kopi needs from a player.
                session.GetTimelineProperties()?.EndTime()?;
                Ok(())
            })();
            if let Err(error) = looked {
                one.problem = error.message();
            }
            list.push(one);
        }
        Ok(list)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_music_players_count() {
        assert_eq!(player_name("Spotify.exe"), Some("Spotify"));
        assert_eq!(player_name("SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify"), Some("Spotify"));
        assert_eq!(player_name("AppleInc.AppleMusicWin_nzyj5cx40ttqa!App"), Some("Apple Music"));
        assert_eq!(player_name("chrome.exe"), None);
    }

    #[test]
    fn apple_music_artist_field_is_split() {
        assert_eq!(split_artist("Folders \u{2014} Kites", ""), ("Folders".into(), "Kites".into()));
        assert_eq!(split_artist("Folders", "Kites"), ("Folders".into(), "Kites".into()));
    }

    #[test]
    fn position_moves_only_while_playing() {
        assert_eq!(advanced(10.0, 2.0, true, 100.0), 12.0);
        assert_eq!(advanced(10.0, 2.0, false, 100.0), 10.0);
        assert_eq!(advanced(10.0, 1.0e9, true, 100.0), 10.0);
        assert_eq!(advanced(99.0, 5.0, true, 100.0), 100.0);
    }
}
