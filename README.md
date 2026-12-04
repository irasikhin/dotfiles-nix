# dotfiles-nix

NixOS + Home Manager configs for `irnixos`. One flake, two targets:
`.#irnixos` (system) and `.#ir@irnixos` (user).

The checkout has to stay at `/home/ir/dotfiles-nix`, since `flake.nix`
hardcodes that path as `flakeDir`.

## Install

```sh
git clone git@github.com:irasikhin/dotfiles-nix.git /home/ir/dotfiles-nix
cd /home/ir/dotfiles-nix
```

Put the sops age key at `~/.config/sops/age/dotfiles-nix.txt`. Copy it from
another machine, it is not in the repo. On new hardware regenerate
`nixos/hardware-configuration.nix`, add the host key from
`ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub` to `.sops.yaml`, then run
`just rekey`.

```sh
sudo nixos-rebuild switch --flake .#irnixos
nix run home-manager/master -- switch --flake .#ir@irnixos
```

After the first switch, `nh` and `just` come from the user profile.

## `just`

| Recipe                                                   | What it does                                  |
| -------------------------------------------------------- | --------------------------------------------- |
| `switch` / `build`                                       | Build + activate the system, or build only    |
| `home`                                                   | Build + activate the Home Manager config      |
| `all`                                                    | `switch` then `home`                           |
| `upgrade`                                                | Update all flake inputs, then rebuild both    |
| `update [input]` / `upgrade-<input>`                     | Update one input, with or without a rebuild   |
| `edit-secrets` / `edit-ssh <ctx>` / `rekey`              | Edit or re-encrypt the sops files             |
| `fmt` / `clean`                                          | `treefmt`, `nh clean all`                     |

`just` without arguments lists every recipe, including the per-input
`update-*` and `upgrade-*` shortcuts. `nix develop` provides `nh`, `sops`,
`age`, and `treefmt` before the first switch.
