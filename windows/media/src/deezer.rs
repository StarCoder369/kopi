//! The two Deezer questions kopi asks, to learn a song's tempo. Its replies cannot be read from a web
//! page, so they are asked here.

pub fn search(words: &str) -> Result<String, String> {
    // No real title and artist are this long.
    let words: String = words.chars().take(300).collect();
    crate::web::text(ureq::get("https://api.deezer.com/search").query("q", &words))
}

pub fn track(id: u64) -> Result<String, String> {
    crate::web::text(ureq::get(&format!("https://api.deezer.com/track/{id}")))
}

#[cfg(test)]
mod tests {
    /// Asks the real service, so it only runs when asked for.
    #[test]
    #[ignore]
    fn deezer_answers() {
        let found = super::search("Ode to Joy Beethoven").expect("a search");
        assert!(found.contains("\"data\""));
    }
}
