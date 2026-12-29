# trailcam.sh

The product site for [Trailcam](https://github.com/thesiclab/trailcam), The SiC Lab’s coding agent. Trailcam runs multiple sessions in one terminal, so you can trace code in one chat while tests run in another. The site covers installation, a first session, and optional companions. The landing page works without JavaScript. Only `public/` goes to the web. There are no external fonts or build step.

The site counts visits with The SiC Lab’s self-hosted Umami through a same-origin proxy. Analytics use no cookies, make no third-party requests from the visitor’s browser, and honor Do Not Track.

```sh
curl -fsSL https://trailcam.sh/install | bash
```

Read [the installer](public/install) before running it. It checks the OS and architecture, says which systems are supported (Ubuntu 24.04+ and Debian 13 on Linux x64; on other systems Trailcam runs but Item 17 will not install), prints a plan, and reads `y` or `n` from the terminal, never from the incoming script. The default is no. After installation, open a new terminal and run `trailcam` from your project directory. Use `/login` inside Trailcam for a supported provider, or use a configured local model. See the [Trailcam guide](https://thesiclab.ai/guides/trailcam/). To accept that same plan unattended:

```sh
curl -fsSL https://trailcam.sh/install | bash -s -- --yes
```

The installer targets Linux and macOS on x64 and ARM64. Both package managers require **Bun >=1.4.4 on PATH** to run the CLI. If Bun is missing, the plan includes installing it under your user account (requires curl and unzip). [Bun’s official macOS/Linux command](https://bun.sh/docs/installation) is `curl -fsSL https://bun.com/install | bash`. We download the same script completely over HTTPS before executing it. An older Bun is reported, not silently upgraded.

Default: `bun add -g @thesiclab/trailcam`. For npm, pass `--npm` to the installer (`bash -s -- --npm` when piped), or run `npm install --global @thesiclab/trailcam` yourself. Use a user-writable global prefix. Run the installer as your normal user, never with sudo. If npm’s global prefix is not writable, [configure a user prefix](https://docs.npmjs.com/resolving-eacces-permissions-errors-when-installing-packages-globally): run `npm config set prefix ~/.npm-global` and add `~/.npm-global/bin` to `PATH`. The installer runs the new launcher with `--version` and prints its output. Start a fresh shell if the Bun installer updated your profile.

If the installer finds a Trailcam copy from the other package manager, it offers to remove it after checking the new launcher. With `--yes`, it removes the other copy without asking.

On x86-64 Linux with systemd, the interactive installer offers optional Item 17 setup. Direct Bun/npm installs offer it at first interactive setup. `--yes` does not authorize Item 17 setup or root changes. On a desktop, Item 17 releases with the setup page show their plan and steps in your browser. To install later, run `trailcam item17 install`. See [Item 17 in Trailcam](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/item17.md).

Trailcam verifies the [Item 17 v0.3.0 bootstrap](https://github.com/thesiclab/item17/releases/download/v0.3.0/install-item17.sh) against SHA-256 `769784c6d4fdaa90d025fbdb216a3ff8567719039b8dea4e4d0a69258b3c9d26` before running it. The website installer delegates this step to Trailcam; it does not download or run a separate copy.

To upgrade, run [`trailcam update`](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/releasing.md): it updates a Bun or an npm global installation with the manager that installed it. To remove just the CLI, use `bun remove -g @thesiclab/trailcam` or `npm uninstall --global @thesiclab/trailcam` with the same manager. This does not remove Bun or Trailcam session data.

If you installed the old `trailcam` package, follow the [migration instructions](https://github.com/thesiclab/trailcam#release-channels) to check for a published scoped release before removing the old package. Both packages provide the same command. Your Trailcam settings and sessions stay in place.

## Development

Run from the repository root on Linux (Bash, ShellCheck, util-linux, and Node.js 22 or later):

```sh
shellcheck public/install tests/install.sh
bash tests/install.sh
node --test tests/worker.test.mjs
```

The installer tests use temporary homes, stub package managers, and a fake download. The Worker tests stub Umami requests. Neither test makes outbound requests. For the production hostname, launch prerequisites and permissions, see [DEPLOY.md](DEPLOY.md).

This site and installer are [MIT licensed](LICENSE). Trailcam is an independent fork of [Oh My Pi](https://github.com/can1357/oh-my-pi). Its optional [Essence companion](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/essence.md#licenses) is a separate package, also MIT licensed.
