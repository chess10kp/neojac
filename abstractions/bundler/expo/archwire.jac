graph layers {
    expo | "expo.serve" | "expo-project";

    """The files laid into the space's Expo project: the app's entry and Metro's
    configuration."""
    layer project { expo.index | "/expo/metro.config"; }
}

graph import {
    "expo-project" --> expo { prepare }
    "expo-project" --> "expo.serve" { prepare }
}
