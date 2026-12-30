# User-wide cargo configuration (~/.cargo/config.toml).
#
# Dependency cooldown: the resolver skips crate versions published less than
# a day ago, so `cargo update` / `cargo add` don't pick up a release before
# a compromised or broken one would have been noticed and yanked. Versions
# already in a Cargo.lock are kept. Needs cargo >= 1.100; older cargos ignore
# the key.
#
# One-off override for an urgent fix:
#   CARGO_RESOLVER_INCOMPATIBLE_PUBLISH_AGE=allow cargo update -p <crate>
{ pkgs, ... }:
{
  home.file.".cargo/config.toml".source = (pkgs.formats.toml { }).generate "cargo-config.toml" {
    registry.global-min-publish-age = "1 day";
  };
}
