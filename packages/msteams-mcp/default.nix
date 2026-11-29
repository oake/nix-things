{
  pkgs,
  pname,
}:
let
  inherit (pkgs)
    buildNpmPackage
    fetchFromGitHub
    fetchNpmDeps
    lib
    ;
in
buildNpmPackage (finalAttrs: {
  inherit pname;
  version = "0.32.1";

  src = fetchFromGitHub {
    owner = "m0nkmaster";
    repo = "msteams-mcp";
    tag = "v${finalAttrs.version}";
    hash = "sha256-NHbq3Aldwhr5fbS1FmOXijIyrYbNVOfk6X9vjJxIvL4=";
  };

  # The browser patch does not affect the lockfile.
  npmDeps = fetchNpmDeps {
    inherit (finalAttrs) src;
    name = "${finalAttrs.pname}-${finalAttrs.version}-npm-deps";
    hash = "sha256-mOpXmhBkVzhG6yMB2qmbP5bRVIRpd+oJROM/JUlgcek=";
  };

  patches = [ ./browser-executable.patch ];

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Microsoft Teams MCP server and command-line client";
    homepage = "https://github.com/m0nkmaster/msteams-mcp";
    license = lib.licenses.mit;
    mainProgram = "msteams-mcp";
    platforms = lib.platforms.unix;
  };
})
