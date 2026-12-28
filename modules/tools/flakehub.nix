{
  plugins.flakehub =
    { config, lib, ... }:
    {
      options.nullkomma.flakehub.enable = lib.mkEnableOption "FlakeHub's command `fh` in the dev shell";
      config.perSystem =
        { pkgs, ... }:
        {
          nullkomma.devShell.packages = lib.mkIf config.nullkomma.flakehub.enable [ pkgs.fh ];
        };
    };
}
