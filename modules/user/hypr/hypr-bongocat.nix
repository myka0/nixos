{
  lib,
  pkg-config,
  fetchFromGitHub,
  mkHyprlandPlugin,
}:
mkHyprlandPlugin (finalAttrs: {
  pluginName = "hypr-bongocat";
  version = "unstable-2026-10-28";

  src = fetchFromGitHub {
    owner = "RoundUpSSBM";
    repo = "hypr-bongocat";
    rev = "acd79b0e6fc309e805331e938dc3db76fa5acbbd";
    hash = "sha256-mu6vveCWP+Ve7IukmgfgObay9fDuqNOp471mdmRULWE=";
  };

  nativeBuildInputs = [pkg-config];

  buildPhase = ''
    make all
  '';

  installPhase = ''
    mkdir -p $out/lib
    install -Dm755 hypr-bongocat.so $out/lib/libhypr-bongocat.so
  '';

  meta = {
    homepage = "https://github.com/RoundUpSSBM/hypr-bongocat";
    description = "Hyprland plugin that draws a bongo cat focus indicator";
    license = lib.licenses.bsd3;
  };
})
