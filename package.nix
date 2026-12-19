{ stdenv, lib, zig, pkg-config, libX11, cairo, gtk3, glib, makeWrapper,
  bash, python3, picom, feh, kitty, networkmanagerapplet, pavucontrol,
  brightnessctl, htop, xdg-utils, util-linux, coreutils, gnused, systemd }:
stdenv.mkDerivation {
  pname = "autism-wm";
  version = "1.2.0";
  src = ./.;
  nativeBuildInputs = [ zig pkg-config makeWrapper ];
  buildInputs = [ libX11 cairo gtk3 glib ];
  buildPhase = ''
    runHook preBuild
    export ZIG_GLOBAL_CACHE_DIR="$TMPDIR/zig-global"
    export ZIG_LOCAL_CACHE_DIR="$TMPDIR/zig-local"
    zig build -Doptimize=ReleaseSafe --prefix "$PWD/zig-out"
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    bash ${./package-files.sh} "$out" "$PWD" "$out"
    sed -i '1c#!${python3.withPackages (p: [ p.pillow ])}/bin/python3' "$out/bin/autism-atmosphere"
    patchShebangs "$out/bin"
    for b in autism-wm autism-wm-session autism-search autism-control autism-atmosphere; do
      wrapProgram "$out/bin/$b" --prefix PATH : "$out/bin:${lib.makeBinPath [ bash coreutils gnused picom feh kitty networkmanagerapplet pavucontrol brightnessctl htop xdg-utils util-linux systemd ]}"
    done
    runHook postInstall
  '';
  passthru.providedSessions = [ "autism-wm" ];
  meta.platforms = [ "x86_64-linux" ];
}
