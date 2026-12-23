{
  description = "karenine — interface Quickshell (QML, scripts, assets)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = nixpkgs.legacyPackages.${system};
          }
        );
    in
    {
      # Layout prêt à l'emploi pour ~/.config/quickshell. La config NixOS qui
      # consomme ce flake fait pointer :
      #   home.file.".config/quickshell".source = karenine.packages.${system}.default;
      # (ou l'installe autrement). Plus de copie de fichiers bruts ni de wrappers
      # générés côté config : ce paquet est la seule source de vérité du layout.
      packages = forAllSystems (
        { pkgs, ... }:
        {
          # anna — moteur Rust unifié (thème accent/palette + stats matérielles).
          # Fournit le binaire `anna` (daemon + client + init + msi-rgb-watch) et
          # installe les templates de thème sous $out/share/anna/templates/.
          anna = pkgs.callPackage ./anna/default.nix { };

          # Script du collecteur textfile de node_exporter, sur chaque
          # serveur : ce que node_exporter ne dit pas pour anna (disques,
          # services IA, Wake-on-LAN). Le GPU est lu par un script propre à
          # chaque machine, dans sa config NixOS. Voir anna/metrics/node_extras.py.
          node-extras = pkgs.callPackage ./anna/metrics/package.nix { };

          default = pkgs.stdenvNoCC.mkDerivation {
            pname = "karenine";
            version = "0.1.0";
            src = self;

            dontConfigure = true;
            dontBuild = true;

            installPhase = ''
              runHook preInstall
              mkdir -p "$out"
              cp -r shell.qml lock.qml greeter.qml services panels widgets auth lock greeter assets i18n shaders "$out"/
              runHook postInstall
            '';

            meta = {
              description = "Interface Quickshell (barre, panneaux, chat IA, accordeur, métronome)";
              platforms = systems;
            };
          };
        }
      );

      # `nix flake check` valide que le layout s'assemble ET que le QML passe
      # qmllint sans warning.
      checks = forAllSystems (
        { pkgs, system }:
        {
          build = self.packages.${system}.default;
          # flake8 tourne à la construction du script.
          node-extras = self.packages.${system}.node-extras;

          # Lint QML. qmllint doit connaître les modules Qt6 (qtdeclarative :
          # QtQuick, QtQml, QtCore, QtQuick.Controls/Layouts/Effects) et le module
          # Quickshell — sans ces -I, aucun import ne se résout et il crache des
          # milliers de faux warnings. Les faux positifs résiduels (types C++ de
          # Quickshell mal décrits dans les .qmltypes) sont neutralisés par des
          # directives `// qmllint disable` dans les fichiers concernés.
          #
          # qmllint sort en code 0 même en présence de warnings, donc on échoue
          # nous-mêmes si la sortie contient une ligne Warning/Error.
          qmllint =
            let
              qt = pkgs.qt6.qtdeclarative;
              qs = pkgs.quickshell;
            in
            pkgs.runCommand "karenine-qmllint" { } ''
              log=$(${qt}/bin/qmllint \
                -I ${qt}/lib/qt-6/qml \
                -I ${qs}/lib/qt-6/qml \
                -I ${pkgs.qt6.qtmultimedia}/lib/qt-6/qml \
                $(find ${self} -name '*.qml' -not -path '*/tests/*') 2>&1) || true
              if printf '%s\n' "$log" | grep -qE '^(Warning|Error)'; then
                printf '%s\n' "$log"
                echo "qmllint a signalé des problèmes (voir ci-dessus)" >&2
                exit 1
              fi
              touch $out
            '';

          # Les dictionnaires de i18n/ : toute clé appelée existe en anglais.
          i18n =
            pkgs.runCommand "karenine-i18n" { nativeBuildInputs = [ pkgs.jq ]; } ''
              sh ${self}/tests/i18n-check.sh
              touch $out
            '';

          # Les commandes que le QML envoie à anna existent dans protocol.rs, et
          # chaque qmldir pointe vers des fichiers réels.
          contract = pkgs.runCommand "karenine-contract" { } ''
            sh ${self}/tests/contract-check.sh
            touch $out
          '';

          # Les .qsb versionnés de shaders/ sont bien ceux de leurs sources
          # (qsb est déterministe) : sinon, relancer shaders/build.sh.
          shaders =
            pkgs.runCommand "karenine-shaders" { nativeBuildInputs = [ pkgs.qt6.qtshadertools ]; } ''
              cp -r ${self}/shaders work
              chmod -R u+w work
              sh work/build.sh
              for f in work/*.qsb; do
                cmp "$f" "${self}/shaders/$(basename "$f")" \
                  || { echo "$(basename "$f") n'est plus à jour : shaders/build.sh" >&2; exit 1; }
              done
              touch $out
            '';

          # Tests QML (qmltestrunner, plateforme offscreen) — voir tests/run.sh.
          qmltest =
            pkgs.runCommand "karenine-qmltest"
              {
                nativeBuildInputs = [ pkgs.qt6.qtdeclarative ];
                QT_PLUGIN_PATH = "${pkgs.qt6.qtbase}/${pkgs.qt6.qtbase.qtPluginPrefix}";
              }
              ''
                export HOME=$TMPDIR
                sh ${self}/tests/run.sh ${pkgs.qt6.qtdeclarative}/lib/qt-6/qml
                touch $out
              '';
        }
      );

      devShells = forAllSystems (
        { pkgs, system, ... }:
        {
          default = pkgs.mkShell {
            # Les dépendances de compilation d'anna (pkg-config, alsa-lib…),
            # pour `cargo build` / `cargo test` dans anna/.
            inputsFrom = [ self.packages.${system}.anna ];
            # qtdeclarative fournit qmllint + qmlls + les modules QtQuick/QtQml.
            packages = [
              pkgs.qt6.qtdeclarative
              pkgs.quickshell
              pkgs.clippy
              pkgs.rustfmt
              pkgs.rust-analyzer
            ];
            # Pour `qmllint -E` / `qmlls -E` et le confort en ligne de commande.
            QML_IMPORT_PATH = "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml:${pkgs.quickshell}/lib/qt-6/qml:${pkgs.qt6.qtmultimedia}/lib/qt-6/qml";
          };
        }
      );

      # `programs.karenine.enable = true` (voir nix/home-manager.nix).
      homeManagerModules.default = import ./nix/home-manager.nix self;

      formatter = forAllSystems ({ pkgs, ... }: pkgs.nixfmt-rfc-style);
    };
}
