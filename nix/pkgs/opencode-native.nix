{ stdenvNoCC, fetchurl }:
stdenvNoCC.mkDerivation (final: {
  pname = "opencode-native";
  version = "0.1.0-preview.10";
  src = fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/cli-rs-v${final.version}/opencode-native-${final.version}-aarch64-apple-darwin.tar.gz";
    hash = "sha256-c0olSdg5VkaQe+ZPbHhBO3V4Ul2B0P8sbQbGzTOYQrM=";
  };
  # patching/stripping would break Anomaly's code signature
  dontFixup = true;
  installPhase = ''
    mkdir -p $out/lib/opencode-native $out/bin
    cp -R . $out/lib/opencode-native/
    ln -s $out/lib/opencode-native/opencode-native $out/bin/opencode-native
  '';
  meta.platforms = [ "aarch64-darwin" ];
})
