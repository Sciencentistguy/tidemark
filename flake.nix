{
  description = "A system monitor for the macOS menu bar";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "aarch64-darwin";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system} = {
        default = self.packages.${system}.tidemark;
        tidemark = pkgs.callPackage ./package.nix { };
      };
      formatter.${system} = pkgs.nixfmt;
    };
}
