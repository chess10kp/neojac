pub struct Wrapped(String);

impl std::ops::Deref for Wrapped {
    type Target = String;

    fn deref(&self) -> &String {
        &self.0
    }
}

pub struct Board;

impl Board {
    pub fn new() -> Self {
        Self
    }

    pub fn text(&self) -> Option<Wrapped> {
        Some(Wrapped("sample".into()))
    }
}
