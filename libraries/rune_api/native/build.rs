fn main() {
    println!("cargo:rerun-if-env-changed=RUNE_PROBE_XKB_LIB_DIR");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("linux") {
        // Link the neojac-built static libxkbcommon when its directory is named,
        // else the system library, so a check or a build on a host that has one
        // needs no setup.
        match std::env::var("RUNE_PROBE_XKB_LIB_DIR") {
            Ok(directory) => {
                println!("cargo:rustc-link-search=native={directory}");
                println!("cargo:rustc-link-lib=static=xkbcommon");
            }
            Err(_) => println!("cargo:rustc-link-lib=xkbcommon"),
        }
        println!("cargo:rerun-if-changed=compat.c");
        cc::Build::new()
            .file("compat.c")
            .compile("neojac_rune_compat");
    }
}
