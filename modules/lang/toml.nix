{
  plugins.toml =
    { config, lib, ... }:
    {
      options.nullkomma.toml.enable = lib.mkEnableOption "formatting of TOML";
      config.perSystem.treefmt.programs.toml-sort.enable = lib.mkIf config.nullkomma.toml.enable (
        lib.mkDefault true
      );
    };
}
