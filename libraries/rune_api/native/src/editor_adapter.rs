use super::*;

// An owned draft for Rune Kit constructors. No borrow of a live editor
// survives the snapshot operation.
pub fn editor_draft(initial: impl Into<String>) -> rune::TextEdit {
    rune::TextEdit::new(initial)
}

impl ComponentHost {
    pub fn editor_snapshot(&self, id: &EditorId) -> Option<rune::TextEdit> {
        self.draft(id, |draft| draft.edit.clone())
    }
}

pub fn editor_width(points: f32) -> Option<f32> {
    (points.is_finite() && points > 0.).then_some(points)
}

#[test]
fn editor_snapshot_survives_retirement() {
    let host = ComponentHost::new(200., 100.);
    let other = ComponentHost::new(200., 100.);
    let id = host.editor("a日");
    assert!(other.editor_snapshot(&id).is_none());
    let saved = host.editor_snapshot(&id).unwrap();
    assert!(host.editor_replace(&id, "after"));
    assert!(host.close());
    assert!(host.editor_snapshot(&id).is_none());
    assert_eq!(saved.text, "a日");
    assert!(editor_width(f32::NAN).is_none());
    assert!(editor_width(-1.).is_none());
}
