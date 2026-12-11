{
  description = "Parse code fences from anywhere";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    systems.url = "github:UnstoppableMango/nix-systems";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    gomod2nix = {
      url = "github:nix-community/gomod2nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.inputs.systems.follows = "systems";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    mangonix = {
      url = "github:UnstoppableMango/nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
      inputs.gomod2nix.follows = "gomod2nix";
      inputs.systems.follows = "systems";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import inputs.systems;
      imports = with inputs; [
        mangonix.flakeModules.ci
        systems.flakeModule or { }
        treefmt-nix.flakeModule
      ];

      perSystem =
        {
          inputs',
          pkgs,
          lib,
          ...
        }:
        let
          inherit (inputs'.gomod2nix.legacyPackages) gomod2nix mkGoEnv buildGoApplication;

          go = pkgs.go_1_27;
          goEnv = mkGoEnv { pwd = ./.; };

          version = "0.0.5";
          fenced = buildGoApplication {
            pname = "fenced";
            inherit version;

            go = go;
            modules = ./gomod2nix.toml;
            src = lib.cleanSource ./.;

            ldFlags = [
              "-X github.com/unstoppablemango/fenced/cmd.Version=${version}"
            ];

            nativeBuildInputs = [ pkgs.ginkgo ];

            checkPhase = ''
              ginkgo -r -v --race --trace
            '';

            meta = {
              description = "Parse code fences from anywhere";
              homepage = "https://github.com/UnstoppableMango/fenced";
              license = lib.licenses.mit;
              maintainers = with lib.maintainers; [ UnstoppableMango ];
              mainProgram = "fenced";
            };
          };

          ctr = pkgs.dockerTools.streamLayeredImage {
            name = "fenced";
            tag = version;

            contents = pkgs.buildEnv {
              name = "image-root";
              paths = [ fenced ];
              pathsToLink = [ "/bin" ];
            };

            config = {
              Workdir = "/data";
              Entrypoint = [ "/bin/fenced" ];
            };
          };
        in
        {
          packages = {
            inherit fenced ctr;
            default = fenced;
          };

          apps = {
            default = {
              type = "app";
              program = lib.getExe fenced;
              meta = fenced.meta;
            };

            version = {
              type = "app";
              program = lib.getExe (
                pkgs.writeShellScriptBin "version" ''
                  echo -n "${version}"
                ''
              );
            };
          };

          devShells.default = pkgs.mkShellNoCC {
            packages = with pkgs; [
              bashInteractive
              docker
              ginkgo
              go
              goEnv
              golangci-lint
              gomod2nix
              goreleaser
              nix
              nixfmt
              podman
              watchexec
            ];

            DOCKER = "${pkgs.docker}/bin/docker";
            GINKGO = "${pkgs.ginkgo}/bin/ginkgo";
            GO = "${go}/bin/go";
            GOMOD2NIX = "${gomod2nix}/bin/gomod2nix";
            GOLANGCI = "${pkgs.golangci-lint}/bin/golangci-lint";
            GORELEASER = "${pkgs.goreleaser}/bin/goreleaser";
            NIX = "${pkgs.nix}/bin/nix";
            PODMAN = "${pkgs.podman}/bin/podman";
            WATCHEXEC = "${pkgs.watchexec}/bin/watchexec";
          };

          treefmt = {
            programs.actionlint.enable = true;
            programs.gofmt.enable = true;
            programs.nixfmt.enable = true;
          };
        };
    };
}
