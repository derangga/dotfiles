{
  fetchurl,
  lib,
  stdenvNoCC,
}:
let
  version = "0.20.0";

  target =
    {
      aarch64-darwin = {
        name = "aarch64-apple-darwin";
        hash = "sha256-PY5hlfOe1kdDNSIrQU+FK1NHv4U0d6BU1oNcKthuYxU=";
      };
      x86_64-darwin = {
        name = "x86_64-apple-darwin";
        hash = "sha256-MtF1BKJpZPV3JQPvJr3cpYk2jAnqAdCDHUw1AMgXv5A=";
      };
    }
    .${stdenvNoCC.hostPlatform.system} or (throw "leaf: unsupported system ${stdenvNoCC.hostPlatform.system}");
in
# The release binary, not the upstream package.nix: that one is stale and builds without the Rex browser helper.
stdenvNoCC.mkDerivation {
  pname = "leaf";
  inherit version;

  src = fetchurl {
    url = "https://github.com/DeepanshuMishraa/leaf/releases/download/v${version}/leaf-${target.name}.tar.gz";
    inherit (target) hash;
  };

  sourceRoot = ".";
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 leaf $out/bin/leaf
    runHook postInstall
  '';

  meta = {
    description = "Read PDFs, markdown files and web articles in the terminal, and review diffs";
    homepage = "https://github.com/DeepanshuMishraa/leaf";
    license = lib.licenses.mit;
    platforms = lib.platforms.darwin;
    mainProgram = "leaf";
  };
}
