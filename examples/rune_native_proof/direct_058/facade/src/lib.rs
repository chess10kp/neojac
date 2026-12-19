pub fn make_el() -> rune::El {
    rune::el()
}

#[link(name = "xkbcommon", kind = "static")]
unsafe extern "C" {}
