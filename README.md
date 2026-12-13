# trailcam.sh

The install site for [Trailcam](https://github.com/thesiclab/trailcam), The SiC Lab’s terminal coding counterpart. The landing page works without JavaScript. Only `public/` goes to the web. No analytics, external fonts, or build step.

```sh
curl -fsSL https://trailcam.sh/install | bash
```

Read [the installer](public/install) before running it. It checks the OS and architecture, says which systems are supported (Ubuntu 24.04+ and Debian 13 on Linux x64; on other systems Trailcam runs but Item 17 will not install), prints a plan, and reads `y` or `n` from the terminal, never from the incoming script. The default is no. When it is done, open a new terminal and run `trailcam setup`. To accept that same plan unattended:

```sh
curl -fsSL https://trailcam.sh/install | bash -s -- --yes
```

The installer targets Linux and macOS on x64 and ARM64. Both package managers require **Bun >=1.4.4 on PATH** to run the CLI. If Bun is missing, the plan includes installing it under your user account (requires curl and unzip). [Bun’s official macOS/Linux command](https://bun.sh/docs/installation) is `curl -fsSL https://bun.com/install | bash`. We download the same script completely over HTTPS before executing it. An older Bun is reported, not silently upgraded.

Default: `bun add -g @thesiclab/trailcam`. For npm, pass `--npm` to the installer (`bash -s -- --npm` when piped), or run `npm install --global @thesiclab/trailcam` yourself. Use a user-writable global prefix. Run the installer as your normal user, never with sudo. If npm’s global prefix is not writable, [configure a user prefix](https://docs.npmjs.com/resolving-eacces-permissions-errors-when-installing-packages-globally): run `npm config set prefix ~/.npm-global` and add `~/.npm-global/bin` to `PATH`. The installer runs the new launcher with `--version` and prints its output. Start a fresh shell if the Bun installer updated your profile.

If the installer finds a Trailcam copy from the other package manager, it offers to remove it after checking the new launcher. With `--yes`, it removes the other copy without asking.

Item 17 is off by default. On Linux x64 with systemd, pass `--with-item17` to prepare verified files as your user. `--yes` does not authorize root. Run `trailcam item17 install` separately to see the system plan and decide. Direct Bun/npm users can start with the same command. See [Item 17 in Trailcam](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/item17.md).

To upgrade, run [`trailcam update`](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/home.md#update): it updates a Bun or an npm global installation with the manager that installed it. To remove just the CLI, use `bun remove -g @thesiclab/trailcam` or `npm uninstall --global @thesiclab/trailcam` with the same manager. This does not remove Bun or Trailcam session data.

If you installed the old `trailcam` package, remove it with the original manager (`bun remove -g trailcam` or `npm uninstall -g trailcam`) before installing the scoped package. Both packages provide the same command. Your Trailcam settings and sessions stay in place.

## Development

Run from the repository root on Linux (Bash, ShellCheck and util-linux):

```sh
shellcheck public/install tests/install.sh
bash tests/install.sh
```

The tests use temporary homes, stub package managers, and a fake download. They never fetch or install software. For the production hostname, launch prerequisites and permissions, see [DEPLOY.md](DEPLOY.md).

This site and installer are [MIT licensed](LICENSE). Trailcam is an independent fork of [Oh My Pi](https://github.com/can1357/oh-my-pi). Its optional [Essence companion](https://github.com/thesiclab/trailcam/blob/main/docs/trailcam/essence.md#licenses) is a separate package, also MIT licensed.
