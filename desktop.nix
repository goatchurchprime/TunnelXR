{ pkgs }:
let
  inherit (pkgs) lib;
  godot = "${pkgs.godot_4_8}/bin/godot4";

  source = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./project.godot ./icon.svg ./icon.svg.import ./openxr_action_map.tres
      ./IntercomDesktop.tscn ./IntercomVR.tscn ./intercom
      ./desktop_avatars.json ./credits
      ./World/Headtorch.tscn ./World/cave_environment.tscn
      ./addons/survex/cave_sky.tres
    ];
  };

  # Use the project's GodotEnv pins, including separate revisions for
  # different addons from one repository. Release ZIPs also need content hashes.
  addons = (builtins.fromJSON (builtins.readFile ./addons.jsonc)).addons;
  zipHashes = {
    mqtt = "sha256-8fJB35UuMzBhLy/MFpQZ7hKrnrxBlQd1kY695a2hN2w=";
    steam_spatial = "sha256-bdXYmzmpRfjZCARIdqL7b6M6fi7xZgTzGsuzkDvC3ZE=";
    twovoip = "sha256-HH+WGAKlcJfxKtQRYNyDDWKjwYGnzvbOutV+q7QQVRw=";
    webrtc = "sha256-mOlEaSF0DZlb2cob5IeY3Dws7tUeBEolzhizz/EfVuU=";
  };
  installAddon = name: addon:
    let
      path = lib.escapeShellArg addon.subfolder;
      target = lib.escapeShellArg "addons/${name}";
    in
    if addon.source == "remote" then
      let
        parts = builtins.match "https://github[.]com/([^/]+)/([^/]+)[.]git" addon.url;
        repo = builtins.fetchTree {
          type = "github";
          owner = builtins.elemAt parts 0;
          repo = builtins.elemAt parts 1;
          rev = addon.checkout;
        };
      in ''
        cp -R ${repo.outPath}/${path} ${target}
      ''
    else if addon.source == "zip" then
      let
        archive = pkgs.fetchurl { inherit (addon) url; hash = zipHashes.${name}; };
      in ''
        unzip -q ${archive} '${addon.subfolder}/*' -d "$TMPDIR/${name}"
        cp -R "$TMPDIR/${name}"/${path} ${target}
      ''
    else throw "Unsupported desktop addon source for ${name}";

  # The embedded editor looks beside the project for the Java symbol library.
  symbols = builtins.fetchTree {
    type = "github";
    owner = "CaveSurveying";
    repo = "tunnelx";
    rev = "7f1402cb8e515192c1b47a9e96421b1b84d5aa22";
  };
  desktop = pkgs.runCommand "tunnelxr-desktop" {
    nativeBuildInputs = [ pkgs.unzip ];
  } ''
    mkdir -p "$out/app" "$out/tunnelx"
    cp -R ${symbols.outPath}/symbols "$out/tunnelx/"
    cd "$out/app"
    cp -R ${source}/. .
    chmod -R u+w .
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList installAddon addons)}

    # Build the import cache once, before the project becomes read-only.
    chmod -R u+w addons
    export HOME="$TMPDIR"
    ${godot} --headless --audio-driver Dummy --xr-mode off --import --path . >"$TMPDIR/import.log" 2>&1 || {
      tail -100 "$TMPDIR/import.log" >&2
      exit 1
    }
    if grep -A3 'ERROR:' "$TMPDIR/import.log" >&2; then exit 1; fi
    test -s .godot/extension_list.cfg
  '';
in {
  type = "app";
  program = toString (pkgs.writeShellScript "tunnelxr-desktop" ''
    exec ${godot} --xr-mode off --path ${desktop}/app "$@"
  '');
}
