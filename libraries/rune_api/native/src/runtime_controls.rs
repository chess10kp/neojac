use super::*;

impl ComponentHost {
    fn with_engine<T>(&self, op: impl FnOnce(&mut Runtime<App>) -> T) -> Option<T> {
        let mut slot = self.runtime.try_borrow_mut().ok()?;
        // Never restore a partially updated engine if a callback unwinds.
        let mut rt = slot.take()?;
        let answer = op(&mut rt);
        *slot = Some(rt);
        Some(answer)
    }

    pub fn set_system_dark(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_system_dark(enabled)).is_some()
    }

    pub fn set_maximized(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_maximized(enabled)).is_some()
    }

    pub fn set_full_screen(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_full_screen(enabled)).is_some()
    }

    pub fn set_full_keyboard_access(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_full_keyboard_access(enabled)).is_some()
    }

    pub fn set_tab_visits_controls(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_tab_visits_controls(enabled)).is_some()
    }

    pub fn set_system_increased_contrast(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_system_increased_contrast(enabled)).is_some()
    }

    pub fn set_system_reduced_motion(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_system_reduced_motion(enabled)).is_some()
    }

    pub fn set_system_scroller_overlay(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_system_scroller_overlay(enabled)).is_some()
    }

    pub fn set_system_scroller_jumps(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_system_scroller_jumps(enabled)).is_some()
    }

    pub fn set_srgb_blend(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_srgb_blend(enabled)).is_some()
    }

    pub fn set_modifier_keys(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_modifier_keys(enabled)).is_some()
    }

    pub fn set_media_keys(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_media_keys(enabled)).is_some()
    }

    pub fn set_wheel_glide(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_wheel_glide(enabled)).is_some()
    }

    pub fn set_live_visible(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.set_live_visible(enabled)).is_some()
    }

    pub fn window_focus(&self, enabled: bool) -> bool {
        self.with_engine(|rt| rt.window_focus(enabled)).is_some()
    }

    pub fn invalidate(&self) -> bool {
        self.with_engine(|rt| rt.invalidate()).is_some()
    }

    pub fn settle_all(&self) -> bool {
        self.with_engine(|rt| rt.settle_all()).is_some()
    }

    pub fn cancel_pointer(&self) -> bool {
        self.with_engine(|rt| rt.cancel_pointer()).is_some()
    }

    pub fn pointer_leave(&self) -> bool {
        self.with_engine(|rt| rt.pointer_leave()).is_some()
    }

    pub fn wheel_began(&self) -> bool {
        self.with_engine(|rt| rt.wheel_began()).is_some()
    }

    pub fn wheel_ended(&self) -> bool {
        self.with_engine(|rt| rt.wheel_ended()).is_some()
    }

    pub fn finish_composition(&self) -> bool {
        self.with_engine(|rt| rt.finish_composition()).is_some()
    }

    pub fn drag_files_leave(&self) -> bool {
        self.with_engine(|rt| rt.drag_files_leave()).is_some()
    }

    pub fn pointer_move(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.pointer_move(x, y)).is_some()
    }

    pub fn pointer_down(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.pointer_down(x, y)).is_some()
    }

    pub fn pointer_up(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.pointer_up(x, y)).is_some()
    }

    pub fn pointer_motion(&self, dx: f32, dy: f32) -> bool {
        if !dx.is_finite() || !dy.is_finite() { return false; }
        self.with_engine(|rt| rt.pointer_motion(dx, dy)).is_some()
    }

    pub fn secondary_down(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.secondary_down(x, y)).is_some()
    }

    pub fn secondary_up(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.secondary_up(x, y)).is_some()
    }

    pub fn smart_magnify(&self, x: f32, y: f32) -> bool {
        if !x.is_finite() || !y.is_finite() { return false; }
        self.with_engine(|rt| rt.smart_magnify(x, y)).is_some()
    }

    pub fn wheel(&self, x: f32, y: f32, dy: f32) -> bool {
        if !x.is_finite() || !y.is_finite() || !dy.is_finite() { return false; }
        self.with_engine(|rt| rt.wheel(x, y, dy)).is_some()
    }

    pub fn wheel_xy(&self, x: f32, y: f32, dx: f32, dy: f32) -> bool {
        if !x.is_finite() || !y.is_finite() || !dx.is_finite() || !dy.is_finite() { return false; }
        self.with_engine(|rt| rt.wheel_xy(x, y, dx, dy)).is_some()
    }

    pub fn fling(&self, x: f32, y: f32, velocity: f32) -> bool {
        if !x.is_finite() || !y.is_finite() || !velocity.is_finite() { return false; }
        self.with_engine(|rt| rt.fling(x, y, velocity)).is_some()
    }

    pub fn fling_xy(&self, x: f32, y: f32, vx: f32, vy: f32) -> bool {
        if !x.is_finite() || !y.is_finite() || !vx.is_finite() || !vy.is_finite() { return false; }
        self.with_engine(|rt| rt.fling_xy(x, y, vx, vy)).is_some()
    }

    pub fn window_scale(&self) -> Option<f32> {
        self.with_engine(|rt| rt.window_scale())
    }

    pub fn input_scale(&self) -> Option<f32> {
        self.with_engine(|rt| rt.input_scale())
    }

    pub fn zoom(&self) -> Option<f32> {
        self.with_engine(|rt| rt.zoom())
    }

    pub fn content_height(&self) -> Option<f32> {
        self.with_engine(|rt| rt.content_height())
    }

    pub fn reveal_fps(&self) -> Option<f32> {
        self.with_engine(|rt| rt.reveal_fps())
    }

    pub fn a11y_json(&self) -> Option<String> {
        self.with_engine(|rt| rt.a11y_json())
    }

    pub fn system_reduced_motion(&self) -> Option<bool> {
        self.with_engine(|rt| rt.system_reduced_motion())
    }

    pub fn system_scroller_overlay(&self) -> Option<bool> {
        self.with_engine(|rt| rt.system_scroller_overlay())
    }

    pub fn system_scroller_jumps(&self) -> Option<bool> {
        self.with_engine(|rt| rt.system_scroller_jumps())
    }

    pub fn overlay_scroll_bars(&self) -> Option<bool> {
        self.with_engine(|rt| rt.overlay_scroll_bars())
    }

    pub fn srgb_blend(&self) -> Option<bool> {
        self.with_engine(|rt| rt.srgb_blend())
    }

    pub fn modifier_keys(&self) -> Option<bool> {
        self.with_engine(|rt| rt.modifier_keys())
    }

    pub fn media_keys(&self) -> Option<bool> {
        self.with_engine(|rt| rt.media_keys())
    }

    pub fn has_focus(&self) -> Option<bool> {
        self.with_engine(|rt| rt.has_focus())
    }

    pub fn has_secure_focus(&self) -> Option<bool> {
        self.with_engine(|rt| rt.has_secure_focus())
    }

    pub fn pressing(&self) -> Option<bool> {
        self.with_engine(|rt| rt.pressing())
    }

    pub fn pointer_locked(&self) -> Option<bool> {
        self.with_engine(|rt| rt.pointer_locked())
    }

    pub fn touching(&self) -> Option<bool> {
        self.with_engine(|rt| rt.touching())
    }

    pub fn has_pending_input(&self) -> Option<bool> {
        self.with_engine(|rt| rt.has_pending_input())
    }

    pub fn dragging_files(&self) -> Option<bool> {
        self.with_engine(|rt| rt.dragging_files())
    }

    pub fn file_dialog_multiple(&self) -> Option<bool> {
        self.with_engine(|rt| rt.file_dialog_multiple())
    }

    pub fn live_pending(&self) -> Option<bool> {
        self.with_engine(|rt| rt.live_pending())
    }

    pub fn tracing(&self) -> Option<bool> {
        self.with_engine(|rt| rt.tracing())
    }

    pub fn elements_count(&self) -> Option<i64> {
        self.with_engine(|rt| rt.elements().len() as i64)
    }

    pub fn hit_regions_count(&self) -> Option<i64> {
        self.with_engine(|rt| rt.hit_regions().len() as i64)
    }

    pub fn help_regions_count(&self) -> Option<i64> {
        self.with_engine(|rt| rt.help_regions().len() as i64)
    }

    pub fn matched_handovers_count(&self) -> Option<i64> {
        self.with_engine(|rt| rt.matched_handovers().len() as i64)
    }

    pub fn set_titlebar_inset(&self, value: f32) -> bool {
        if !value.is_finite() || value < 0. { return false; }
        self.with_engine(|rt| rt.set_titlebar_inset(value)).is_some()
    }

    pub fn set_native_titlebar_band(&self, value: f32) -> bool {
        if !value.is_finite() || value < 0. { return false; }
        self.with_engine(|rt| rt.set_native_titlebar_band(value)).is_some()
    }

    pub fn set_reveal_fps(&self, value: f32) -> bool {
        if !value.is_finite() || value < 0. { return false; }
        self.with_engine(|rt| rt.set_reveal_fps(value)).is_some()
    }

    pub fn set_viewport(&self, width: f32, height: f32, scale: f32) -> bool {
        if ![width, height, scale].iter().all(|v| v.is_finite() && *v > 0.) { return false; }
        self.with_engine(|rt| rt.set_viewport((width, height), scale)).is_some()
    }

    pub fn set_safe_area(&self, top: f32, right: f32, bottom: f32, left: f32) -> bool {
        if ![top, right, bottom, left].iter().all(|v| v.is_finite() && *v >= 0.) { return false; }
        self.with_engine(|rt| rt.set_safe_area([top, right, bottom, left])).is_some()
    }

    pub fn window_width(&self) -> Option<f32> {
        self.with_engine(|rt| rt.window_viewport().0)
    }

    pub fn window_height(&self) -> Option<f32> {
        self.with_engine(|rt| rt.window_viewport().1)
    }

    pub fn step_frame(&self, seconds: f64) -> bool {
        if !seconds.is_finite() || seconds < 0. { return false; }
        self.with_engine(|rt| rt.frame(seconds)).is_some()
    }

    pub fn set_language(&self, language: &str) -> bool {
        self.with_engine(|rt| rt.set_languages([language])).is_some()
    }

    pub fn set_emoji_family(&self, family: &str) -> bool {
        self.with_engine(|rt| rt.set_emoji_family(Some(family))).is_some()
    }

    pub fn clear_emoji_family(&self) -> bool {
        self.with_engine(|rt| rt.set_emoji_family(None)).is_some()
    }

    pub fn set_font_families(&self, sans: &str, mono: &str) -> bool {
        self.with_engine(|rt| rt.set_font_families(sans, mono)).is_some()
    }

    pub fn font_sans(&self) -> Option<String> {
        self.with_engine(|rt| rt.font_families().0.to_owned())
    }

    pub fn font_mono(&self) -> Option<String> {
        self.with_engine(|rt| rt.font_families().1.to_owned())
    }

    pub fn emoji_family(&self) -> Option<String> {
        self.with_engine(|rt| rt.emoji_family().unwrap_or_default().to_owned())
    }

    pub fn has_element(&self, key: &str) -> Option<bool> {
        self.with_engine(|rt| rt.find(key).is_some())
    }

    pub fn contains_point(&self, key: &str, x: f32, y: f32) -> Option<bool> {
        self.with_engine(|rt| rt.contains(key, x, y))
    }

    pub fn has_popup(&self) -> Option<bool> {
        self.with_engine(|rt| rt.popup_menu().is_some())
    }

    pub fn has_file_dialog(&self) -> Option<bool> {
        self.with_engine(|rt| rt.file_dialog().is_some())
    }

    pub fn has_selection(&self) -> Option<bool> {
        self.with_engine(|rt| rt.selection().is_some())
    }

    pub fn has_pointer(&self) -> Option<bool> {
        self.with_engine(|rt| rt.pointer().is_some())
    }

    pub fn has_deadline(&self) -> Option<bool> {
        self.with_engine(|rt| rt.wake_deadline().is_some())
    }

    pub fn has_tooltip(&self) -> Option<bool> {
        self.with_engine(|rt| rt.help_tooltip().is_some())
    }
}
