{
  description = "Gleam project";
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs = {
    self,
    nixpkgs,
    git-hooks,
    treefmt-nix,
  }: let
    supportSystems = [
      "x86_64-linux"
      "aarch64-darwin"
    ];
    forAllSystems = nixpkgs.lib.genAttrs supportSystems;
    pkgsFor = system:
      import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg:
          builtins.elem (nixpkgs.lib.getName pkg) [
          ];
      };
    treefmtEval = forAllSystems (system: treefmt-nix.lib.evalModule (pkgsFor system) ./treefmt.nix);
  in {
    formatter = forAllSystems (system: treefmtEval.${system}.config.build.wrapper);
    checks = forAllSystems (system: let
      pkgs = pkgsFor system;
    in {
      pre-commit-check = git-hooks.lib.${system}.run {
        src = ./.;
        hooks = {
          deadnix.enable = true;
          gleam = {
            enable = true;
            name = "gleam test";
            entry = "${nixpkgs.lib.getExe pkgs.gleam} test";
            files = "\\.gleam$";
            pass_filenames = false;
            stages = ["pre-commit"];
          };
          treefmt = {
            enable = true;
            package = treefmtEval.${system}.config.build.wrapper;
          };
        };
      };
      formatting = treefmtEval.${system}.config.build.check self;
    });
    apps = forAllSystems (system: let
      pkgs = pkgsFor system;
      buildScript = pkgs.writeShellApplication {
        name = "build-site";
        runtimeInputs = with pkgs; [
          gleam
          tailwindcss_4
          beamPackages.erlang
          beamPackages.rebar3
          imagemagick
        ];
        text = ''
          ./scripts/optimize-images.sh
          gleam run
          tailwindcss -i src/style.css -o dist/style.css --minify
        '';
      };
    in {
      build = {
        type = "app";
        program = "${buildScript}/bin/build-site";
      };
    });
    devShells = forAllSystems (
      system: let
        pkgs = pkgsFor system;
        inherit (self.checks.${system}.pre-commit-check) shellHook enabledPackages;
      in {
        default = pkgs.mkShell {
          inherit shellHook;
          buildInputs = enabledPackages;
          packages = with pkgs; [
            gleam
            tailwindcss_4
            beamPackages.erlang
            beamPackages.rebar3
            inotify-tools
            imagemagick
          ];
        };
      }
    );
  };
}
