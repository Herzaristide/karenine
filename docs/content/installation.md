---
title: Installation
group: Usage
summary: Install karenine through the flake (recommended) or by hand outside NixOS.
links: [configuration, development, architecture]
---

# Installation

## Through the flake (recommended)

Import the Home-Manager module and enable it:

```nix
imports = [ inputs.karenine.homeManagerModules.default ];

programs.karenine = {
  enable = true;
  primaryMonitor = "eDP-1";
};
```

It installs the layout in `~/.config/quickshell`, runs the `anna` daemon as a
user service, renders the color templates and makes the Explorer the file
manager of other applications (`explorer.enable = false` to opt out). The
options are in `nix/home-manager.nix`. Two things stay on the configuration
side: launching `quickshell` with the session, and the `termfilechooser`
portal for the “Open… / Save…” dialogs.

Without the module, `packages.default` is the layout and `packages.anna` the
daemon.

anna reads its messages from the dictionaries of the installed layout,
`~/.config/quickshell/i18n`; set `KARENINE_I18N` if the layout lives
elsewhere (see [Languages](#languages)).

## By hand (outside NixOS)

1. Copy/symlink the repository's content into `~/.config/quickshell/`
   (keeping the subfolders).
2. Build and run the `anna` daemon (`cargo build --release` in `anna/`,
   needs `alsa-lib` + `pkg-config`).
3. Run `quickshell`.

Thanks to relative paths and the `anna` socket (see
[Architecture](#architecture)), no prefix setting is needed.

## Next

- Adjust the [hard-coded settings](#configuration) (screen, accent).
- To contribute, see [Development](#development).
