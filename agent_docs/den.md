# Editing den.nix

The flake pins den to the version in `flake.nix`. These four points are easy to break.

- den calls `instantiate` with `{ modules = [ ... ]; }` and no `specialArgs`. The `mkDarwin` override in `den.nix`
  adds them back and uses the `nix-darwin` input, where den defaults to one named `darwin`.
- den defaults `useGlobalPkgs` and `useUserPackages` to `false`, so `den.schema.host.includes` sets both. If you remove
  them, home-manager builds its own nixpkgs without any warning.
- The `user-shell` and `hostname` batteries are unused on purpose. nix-darwin writes a login shell only for users in
  `users.knownUsers`, so `user-shell` would not replace the `dscl` script in `darwin/configuration.nix`. `hostname`
  would start managing the machine name, which nothing manages today.
- `den.batteries.user-aspects` carries a user aspect's `darwin` settings to the host. Without it they stop arriving
  once den's transition default ends on 2027-01-01, with no evaluation error.
