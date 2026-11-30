//! A short question to a web service, with a limit on time and size.

use std::io::Read;
use std::time::Duration;

const PATIENCE: Duration = Duration::from_secs(6);
/// A reply longer than this is not read.
const LARGEST: u64 = 2 * 1024 * 1024;

pub fn text(request: ureq::Request) -> Result<String, String> {
    let mut text = String::new();
    request
        .set("User-Agent", "lyrics-overlay/0.1")
        .timeout(PATIENCE)
        .call()
        .map_err(|error| error.to_string())?
        .into_reader()
        .take(LARGEST)
        .read_to_string(&mut text)
        .map_err(|error| error.to_string())?;
    Ok(text)
}
