{
  projectRootFile = "flake.nix";

  programs = {
    alejandra.enable = true;
    gleam.enable = true;
    shfmt.enable = true;
    statix.enable = true;
    rumdl-format.enable = true;
    rumdl-check.enable = true;
  };
}
