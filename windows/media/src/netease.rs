//! The two NetEase questions kopi asks. Unofficial and anonymous: no cookies are kept or sent, and if
//! NetEase refuses, nothing else is tried to get around it.

use std::io::Read;
use std::time::Duration;

const PATIENCE: Duration = Duration::from_secs(6);
/// A reply longer than this is not read.
const LARGEST: u64 = 2 * 1024 * 1024;

fn ask(path: &str, query: &[(&str, &str)]) -> Result<String, String> {
    let mut request = ureq::get(&format!("https://music.163.com/api/{path}"))
        .set("Referer", "https://music.163.com/")
        .set("User-Agent", "lyrics-overlay/0.1")
        .timeout(PATIENCE);
    for (name, value) in query {
        request = request.query(name, value);
    }
    let mut text = String::new();
    request
        .call()
        .map_err(|error| error.to_string())?
        .into_reader()
        .take(LARGEST)
        .read_to_string(&mut text)
        .map_err(|error| error.to_string())?;
    Ok(text)
}

/// Songs matching these words, as NetEase's JSON.
pub fn search(words: &str) -> Result<String, String> {
    // No real title and artist are this long.
    let words: String = words.chars().take(300).collect();
    ask("search/get", &[("s", &words), ("type", "1"), ("limit", "10")])
}

/// One song's lyrics, word-timed where NetEase has them, as its JSON.
pub fn lyric(id: u64) -> Result<String, String> {
    ask("song/lyric/v1", &[("id", &id.to_string()), ("lv", "0"), ("yv", "0")])
}

#[cfg(test)]
mod tests {
    /// Asks the real service, so it only runs when asked for.
    #[test]
    #[ignore]
    fn netease_answers() {
        let found = super::search("Ode to Joy Beethoven").expect("a search");
        assert!(found.contains("\"songs\""), "{}", &found[..found.len().min(200)]);
    }
}
