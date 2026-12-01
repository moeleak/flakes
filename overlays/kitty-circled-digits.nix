# Kitty renders circled digits in two cells; Fish and kitten opt in per session.
_final: prev: {
  kitty = prev.kitty.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/kitty-circled-digits.patch ];
  });

  fish = prev.fish.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/fish-circled-digits.patch ];
    # The patch only changes local code, so reuse the existing vendored crates.
    cargoDeps = prev.fish.cargoDeps;
  });
}
