{
  description = "LearnHarness — an adaptive teaching agent harness with persistent knowledge graph";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          nodejs = pkgs.nodejs_22;
          pluginNpmDeps = {
            flashcards = pkgs.fetchNpmDeps {
              src = ./plugins/flashcards;
              hash = "sha256-AGjSn0TFK8jx3VpgAROg9fjhZ7gT6CKBD6vr+FbZJKE=";
            };
            coding-questions = pkgs.fetchNpmDeps {
              src = ./plugins/coding-questions;
              hash = "sha256-P92UdfHo557Ph2LtwY+HsmhVS8sofgH67UwUnMfrzwQ=";
            };
            drawing-pad = pkgs.fetchNpmDeps {
              src = ./plugins/drawing-pad;
              hash = "sha256-UV+F94DtHiJPy0mcv75NCTCltdC1mDoReANdzzYKuG8=";
            };
            rich-code-blocks = pkgs.fetchNpmDeps {
              src = ./plugins/rich-code-blocks;
              hash = "sha256-tNs87f3ECVuT8gHW3bgUskQomA1NkwKMnDkKK10fqeg=";
            };
            ui-showcase = pkgs.fetchNpmDeps {
              src = ./plugins/ui-showcase;
              hash = "sha256-vUnl/uhN+tsKCmbFKZv/OtzM1L6bom0DMNdizVb5iBA=";
            };
          };
        in
        {
          learnharness = pkgs.buildNpmPackage rec {
            pname = "learnharness";
            version = "0.7.0";

            src = pkgs.lib.cleanSourceWith {
              src = ./.;
              filter =
                path: type:
                let
                  baseName = baseNameOf (toString path);
                in
                !(
                  baseName == ".git"
                  || baseName == "data"
                  || baseName == "node_modules"
                  || baseName == ".next"
                  || toString path == toString ./dist
                  || baseName == "auth.json"
                );
            };

            npmDepsHash = "sha256-WAt6vVPjLvypU50IPnmF1Rm2fr+3KK5s9iqjhAeMRH8=";

            inherit nodejs;

            nativeBuildInputs = [
              pkgs.makeWrapper
            ];

            dontNpmPrune = true;
            npmFlags = [ "--legacy-peer-deps" ];

            # Next.js telemetry off
            env = {
              NEXT_TELEMETRY_DISABLED = "1";
            };

            buildPhase = ''
              runHook preBuild
              ${pkgs.lib.concatStringsSep "\n" (
                pkgs.lib.mapAttrsToList (name: deps: ''
                  pushd plugins/${name}
                  if grep -q '"sdk"' package.json; then
                    npm run sdk
                  fi
                  npm_config_cache=${deps} npm ci --offline --ignore-scripts --legacy-peer-deps
                  popd
                '') pluginNpmDeps
              )}
              npm run build
              ${nodejs}/bin/node scripts/build-server.mjs
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p $out/lib/learnharness $out/bin
              cp -r .next/standalone/. $out/lib/learnharness/
              makeWrapper ${nodejs}/bin/node $out/bin/learnharness \
                --add-flags "$out/lib/learnharness/server.js"
              runHook postInstall
            '';

            meta = with pkgs.lib; {
              description = "An adaptive teaching agent harness with persistent knowledge graph";
              homepage = "https://github.com/amosblomqvist/learnharness";
              license = licenses.agpl3Only;
              mainProgram = "learnharness";
              platforms = supportedSystems;
            };
          };

          default = self.packages.${system}.learnharness;
        }
      );

      nixosModules = {
        learnharness =
          { config, pkgs, lib, ... }:
          {
            imports = [ ./nix/module.nix ];
            services.learnharness.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.learnharness;
          };
        default = self.nixosModules.learnharness;
      };
    };
}
