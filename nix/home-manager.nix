# Module home-manager : `programs.karenine.enable = true` installe l'interface,
# le démon anna, ses templates de thème et l'Explorer comme gestionnaire de
# fichiers du bureau.
self:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.karenine;
  packages = self.packages.${pkgs.stdenv.hostPlatform.system};

  configured = pkgs.runCommand "karenine-configured" { } ''
    cp -r ${cfg.package} "$out"
    chmod -R u+w "$out"

    # Écran de la barre (le paquet code "DP-1" en dur pour l'usage standalone).
    substituteInPlace "$out/shell.qml" \
      --replace-warn 'primaryScreen: "DP-1"' 'primaryScreen: "${cfg.primaryMonitor}"'

    # Idem pour le lockscreen : WlSessionLock monte une surface par moniteur,
    # et seul l'écran primaire reçoit le bandeau musique/stats.
    substituteInPlace "$out/lock.qml" \
      --replace-warn 'primaryScreen: "DP-1"' 'primaryScreen: "${cfg.primaryMonitor}"'

    # Icône NixOS épinglée depuis nixpkgs.
    cp ${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake-white.svg "$out/assets/nixos.svg"
  '';

  # Un wrapper plutôt qu'une option de compilation : changer de mot d'éveil ne
  # recompile pas anna.
  wakeWord =
    if lib.elem cfg.anna.wakeWord (cfg.anna.package.wakeWords or [ ]) then
      cfg.anna.wakeWord
    else
      "karenine";
  anna = pkgs.symlinkJoin {
    name = "anna-${wakeWord}";
    paths = [ cfg.anna.package ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/anna" --set ANNA_WAKE_WORD ${wakeWord}
    '';
    inherit (cfg.anna.package) meta;
  };
in
{
  imports = [ ./explorer.nix ];

  options.programs.karenine = {
    enable = lib.mkEnableOption "karenine, l'interface Quickshell, et son moteur anna";

    package = lib.mkOption {
      type = lib.types.package;
      default = packages.default;
      description = "Le layout QML.";
    };

    quickshellPackage = lib.mkPackageOption pkgs "quickshell" { };

    primaryMonitor = lib.mkOption {
      type = lib.types.str;
      default = "DP-1";
      example = "eDP-1";
      description = "Sortie qui reçoit la barre et le bandeau du lockscreen.";
    };

    shortcuts = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
      default = null;
      description = ''
        Raccourcis montrés dans les réglages (shortcuts.json) :
        `{ groups = [ { title; items = [ { keys; desc; where; } ]; } ]; }`.
      '';
    };

    explorer.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        L'Explorer ouvre les dossiers des autres applications, « Afficher dans
        le dossier » et les sélecteurs de fichiers. Ces derniers demandent en
        plus le portail termfilechooser, côté NixOS.
      '';
    };

    anna = {
      package = lib.mkOption {
        type = lib.types.package;
        default = packages.anna;
        description = "Le moteur anna.";
      };

      wakeWord = lib.mkOption {
        type = lib.types.str;
        default = "karenine";
        description = ''
          Mot d'éveil. Sans modèle à ce nom dans le paquet, « karenine ».
        '';
      };

      finalPackage = lib.mkOption {
        type = lib.types.package;
        readOnly = true;
        default = anna;
        defaultText = lib.literalMD "`anna.package`, avec le mot d'éveil";
        description = "anna tel qu'il est installé.";
      };

      templates = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "foot-colors.ini"
          "hyprland-colors.lua"
          "gtk4-colors.css"
          "vesktop-colors.css"
          "kdeglobals"
          "zed-theme.json"
          "foliate-theme.json"
        ];
        description = "Templates de couleurs rendus par anna (anna/templates).";
      };
    };

    theme = {
      accent = lib.mkOption {
        type = lib.types.str;
        default = "#5277c3";
        description = "Accent posé à la première installation seulement.";
      };

      darkMode = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Mode sombre, posé à la première installation seulement.";
      };

      icons = lib.mkOption {
        type = lib.types.str;
        default = "Reversal-Accent";
        description = "Thème d'icônes ; celui par défaut est généré par anna.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      cfg.quickshellPackage
      anna
      pkgs.pulseaudio
    ];

    gtk.iconTheme.name = lib.mkDefault cfg.theme.icons;

    xdg.configFile = {
      "quickshell".source = configured;
      "karenine/shortcuts.json" = lib.mkIf (cfg.shortcuts != null) {
        text = builtins.toJSON cfg.shortcuts;
      };
    }
    // lib.listToAttrs (
      map (
        name:
        lib.nameValuePair "accent/templates/${name}.tmpl" {
          source = "${anna}/share/anna/templates/${name}.tmpl";
        }
      ) cfg.anna.templates
    );

    # Après linkGeneration, pour que les liens du store soient en place.
    home.activation.accentSeed =
      lib.hm.dag.entryAfter
        [
          "writeBoundary"
          "linkGeneration"
        ]
        ''
          accent_dir="$HOME/.config/accent"
          mkdir -p "$accent_dir/fragments"

          if [ ! -s "$accent_dir/accent.hex" ]; then
            printf '%s' "${cfg.theme.accent}" > "$accent_dir/accent.hex"
          fi
          if [ ! -s "$accent_dir/mode.txt" ]; then
            printf '%s' "${if cfg.theme.darkMode then "dark" else "light"}" > "$accent_dir/mode.txt"
          fi
          # Toujours réécrit : la valeur déclarée fait foi.
          printf '%s' "${cfg.theme.icons}" > "$accent_dir/icons_theme.txt"

          # --no-hyprctl : Hyprland ne tourne pas forcément à l'activation.
          ${anna}/bin/anna init --no-hyprctl 2>&1 || true
        '';

    systemd.user.services.anna = {
      Unit = {
        Description = "anna engine daemon (accent/palette theming + hardware stats)";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${anna}/bin/anna";
        # hwstats appelle `sudo dmidecode` et `nvidia-smi`, hors du PATH du
        # wrapper.
        Environment = [
          "PATH=/run/wrappers/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin"
        ];
        Restart = "on-failure";
        RestartSec = "2s";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
