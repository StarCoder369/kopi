//! Finds sudden jumps in the low frequencies, where drum hits are. A translation of the Mac app's
//! BeatDetector.swift; keep them alike.

use std::f64::consts::PI;

const FRAME_SECONDS: f64 = 0.01;
/// Frames after a hit in which another is not counted.
const REFRACTORY: u32 = 28;

pub struct BeatDetector {
    low_cut: f32,
    low1: f32,
    low2: f32,
    energy: f32,
    previous: f32,
    history: Vec<f32>,
    since: u32,
    frame: usize,
    filled: usize,
}

impl BeatDetector {
    pub fn new(sample_rate: f64) -> Self {
        BeatDetector {
            low_cut: (1.0 - (-2.0 * PI * 140.0 / sample_rate).exp()) as f32,
            low1: 0.0,
            low2: 0.0,
            energy: 0.0,
            previous: -20.0,
            history: Vec::new(),
            since: 1000,
            frame: ((sample_rate * FRAME_SECONDS) as usize).max(1),
            filled: 0,
        }
    }

    /// Takes the next samples of one channel. True if a beat began among them.
    pub fn process(&mut self, samples: impl IntoIterator<Item = f32>) -> bool {
        let mut beat = false;
        for sample in samples {
            // A sample that is not a number would silence the filters for good.
            let sample = if sample.is_finite() { sample } else { 0.0 };
            self.low1 += self.low_cut * (sample - self.low1);
            self.low2 += self.low_cut * (self.low1 - self.low2);
            self.energy += self.low2 * self.low2;
            self.filled += 1;
            if self.filled == self.frame {
                self.filled = 0;
                beat |= self.end_frame();
            }
        }
        beat
    }

    fn end_frame(&mut self) -> bool {
        let mean = self.energy / self.frame as f32;
        self.energy = 0.0;
        let level = (mean + 1e-9).ln();
        let rise = (level - self.previous).max(0.0);
        self.previous = level;
        self.since = self.since.saturating_add(1);

        let mut hit = false;
        if self.history.len() >= 20 {
            let count = self.history.len() as f32;
            let average = self.history.iter().sum::<f32>() / count;
            let spread = (self.history.iter().map(|r| (r - average) * (r - average)).sum::<f32>() / count).sqrt();
            // Louder than usual, a real jump, and not near silence.
            hit = rise > average + 1.6 * spread && rise > 0.35 && mean > 1e-6 && self.since >= REFRACTORY;
        }
        self.history.push(rise);
        if self.history.len() > 150 {
            self.history.remove(0);
        }
        if hit {
            self.since = 0;
        }
        hit
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: f64 = 48_000.0;

    /// A low thump of a tenth of a second at the start of every half second.
    fn drums(at: usize) -> f32 {
        let into = at % (RATE as usize / 2);
        if into < RATE as usize / 10 {
            let fade = 1.0 - into as f32 / (RATE as f32 / 10.0);
            0.6 * fade * (2.0 * std::f32::consts::PI * 60.0 * at as f32 / RATE as f32).sin()
        } else {
            0.0
        }
    }

    #[test]
    fn hears_each_drum_and_nothing_in_silence() {
        let mut detector = BeatDetector::new(RATE);
        // Eight seconds in pieces of 10 ms, as sound arrives.
        let hits = (0..800).filter(|piece| detector.process((piece * 480..(piece + 1) * 480).map(drums))).count();
        assert!((13..=16).contains(&hits), "{hits}");
        let mut quiet = BeatDetector::new(RATE);
        assert!(!quiet.process(std::iter::repeat(0.0).take(400_000)));
        assert!(!quiet.process([f32::NAN, f32::INFINITY]));
    }
}
