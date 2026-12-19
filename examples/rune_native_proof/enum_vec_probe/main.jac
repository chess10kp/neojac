import from chords { Chord }

with entry {
    print(Chord.new().mods_on().len() == 2);
}
