extern "C" fn answer(_: *mut std::ffi::c_void) -> i64 {
    42
}
fn main() {
    #[cfg(feature = "proof-counters")]
    if std::env::args().any(|arg| arg == "--double-drop-panic") {
        eprintln!("double_drop_panic_start");
        let result = rune_native_proof::double_drop_panic();
        println!("double_drop_panic_returned result={result}");
        return;
    }
    if std::env::args().any(|arg| arg == "--window" || arg == "--snap") {
        rune_native_proof::run_app();
        return;
    }
    assert_eq!(
        rune_native_proof::rune_check(std::ptr::null_mut(), answer),
        42
    );
    println!("native_baseline_passed callback=42");
}
