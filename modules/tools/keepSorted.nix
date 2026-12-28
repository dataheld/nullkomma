{
  plugins.keepSorted =
    { config, lib, ... }:
    {
      options.nullkomma.keepSorted.enable = lib.mkEnableOption "sorting of blocks marked with [keep-sorted](https://github.com/google/keep-sorted) comments";
      config.perSystem.treefmt.programs.keep-sorted.enable = lib.mkIf config.nullkomma.keepSorted.enable (
        lib.mkDefault true
      );
    };
}
