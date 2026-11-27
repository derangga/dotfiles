{
  fetchurl,
  lib,
  stdenvNoCC,
}:
let
  version = "0.18.4";

  target =
    {
      aarch64-darwin = {
        name = "aarch64-apple-darwin";
        hash = "sha256-i1ieJma647sFeY86a1T9mCB9RZ1HnmcmRabnV+qXSPc=";
      };
      x86_64-darwin = {
        name = "x86_64-apple-darwin";
        hash = "sha256-Jdm6hhg+7c5gyudvLtZRbEv5I6BYDsAKs4ICSi5Ydeg=";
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
