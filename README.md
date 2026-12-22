# T3 Environments for Omarchy

Switch your T3 Code environments on and off from the Omarchy bar, without opening Settings.

![Panel listing three example environments with on/off switches](preview.png)

- One row per environment, with its route, connection status, and switch.
- Changes the same setting as **Settings → Connections**. Nothing is unlinked or unpaired.
- T3 Code stays on whatever you have open.
- Works with the mouse or the keyboard, and follows your Omarchy theme.

This is a community plugin. It is not made by or affiliated with T3 Code or Omarchy.

## Security: read this first

T3 Code has no public way to switch environments from outside the app, so this plugin uses Chromium's remote debugging port. The port listens on `127.0.0.1` only, on a random number chosen at each launch.

**While T3 Code is open, any program running on your computer can use that port to control it**, including your threads and connected environments. Do not enable it on a machine where you don't trust the local users and software.

The port stays off until you choose **Allow panel control**. The plugin sends nothing over the network and has no telemetry.

## Requirements

- Omarchy with the Quickshell plugin API (`qs.Ui` and `qs.Commons`)
- The T3 Code desktop app, started from a `t3code.desktop` launcher

Tested with T3 Code `0.1.17-nightly.20261215.6253`. The plugin calls T3 Code internals, so an update can break it. When that happens, the panel says the version is not supported and changes nothing.

## Install

```bash
omarchy plugin add https://github.com/fbal98/omarchy-t3-environments.git --enable
```

1. Click the server icon in the bar and choose **Allow panel control**. This adds `--remote-debugging-port=0` to `~/.local/share/applications/t3code.desktop` and saves a backup beside it.
2. Quit T3 Code and open it again from the app launcher. Restarting stops running agents.

If T3 Code starts some other way, add `--remote-debugging-port=0` to that command yourself.

## Use

Click a row to switch it, or use the arrow keys and Enter. The local environment is always on.

To open the panel from a keybinding:

```bash
omarchy-shell io.github.fbal98.t3-environments toggle
```

The helper also works from a terminal:

```bash
cd ~/.config/omarchy/plugins/io.github.fbal98.t3-environments
./t3-env status
./t3-env set <environment-id> on
```

If T3 Code is not detected, set the widget's `appBinary` to the path of its executable.

## Remove

Turn the control port off before removing the plugin, then restart T3 Code:

```bash
~/.config/omarchy/plugins/io.github.fbal98.t3-environments/t3-env unsetup
omarchy plugin remove io.github.fbal98.t3-environments
```

## Checks

```bash
omarchy plugin validate .
bash tests/test_launcher.sh
```

## License

MIT
