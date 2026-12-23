fn main() {
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("linux") {
        println!("cargo:rerun-if-changed=compat.c");
        cc::Build::new()
            .file("compat.c")
            .compile("neojac_rune_compat");
    }
}
