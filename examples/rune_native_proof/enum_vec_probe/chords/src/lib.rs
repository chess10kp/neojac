#[derive(Clone, Copy)]
pub enum ChordMod {
    Shift,
    Control,
}

pub struct Chord;

impl Chord {
    pub fn new() -> Self {
        Self
    }

    pub fn mods_on(&self) -> Vec<ChordMod> {
        vec![ChordMod::Shift, ChordMod::Control]
    }
}
