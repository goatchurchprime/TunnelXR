{
  description = "TunnelXR cave survey editor and communicator";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/cdaea047fcab9e534ffff5011e32872ec500665d";

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in {
      apps.${system}.desktop = import ./desktop.nix { inherit pkgs; };
    };
}
