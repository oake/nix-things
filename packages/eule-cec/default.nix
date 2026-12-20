{ pkgs, pname }:
let
  inherit (pkgs) lib rustPlatform;
in
rustPlatform.buildRustPackage (finalAttrs: {
  inherit pname;
  version = "0.1.0";

  src = pkgs.fetchFromGitHub {
    owner = "anna-oake";
    repo = "eule-cec";
    tag = "v${finalAttrs.version}";
    hash = "sha256-4D25R0TUAKayhrAicmJ3C9w7C+lHdzMPmkXUFDzVpns=";
  };

  cargoHash = "sha256-LUUso9iV4Ad8QTkkXJ5O5KoBx7j6muuggCkrPBR4U44=";

  meta = {
    homepage = "https://github.com/anna-oake/eule-cec";
    description = "HDMI-CEC control with a Steam Controller and Flipper Video Game Module";
    license = lib.licenses.mit;
    mainProgram = pname;
    platforms = lib.platforms.linux;
  };
})
