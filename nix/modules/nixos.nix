{ packageFor }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.pangu;
  feature =
    description:
    lib.mkOption {
      type = lib.types.bool;
      default = true;
      inherit description;
    };
in
{
  options.programs.pangu = {
    enable = lib.mkEnableOption "Pangu's system integration";
    package = lib.mkOption {
      type = lib.types.package;
      default = packageFor pkgs;
      description = "Pangu package whose recorder dependencies the system supports.";
    };
    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Existing users granted access to monitor brightness and input automation.";
    };
    fonts.enable = feature "Install Pangu's default fonts system-wide.";
    recording.enable = feature "Enable the privileged GPU recording helper.";
    inputAutomation.enable = feature "Enable ydotool input automation.";
    tablet.enable = feature "Enable uinput access for Android ADB drawing tablets.";
    powerProfiles.enable = feature "Enable the power profile service.";
    upower.enable = feature "Enable UPower device battery reporting.";
    brightness.enable = feature "Enable I2C access for external-monitor brightness.";
  };
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        security.pam.services.pangu = { };
        security.polkit.enable = lib.mkDefault true;
      }
      (lib.mkIf cfg.fonts.enable { fonts.packages = import ../fonts.nix { inherit pkgs; }; })
      (lib.mkIf cfg.recording.enable {
        programs.gpu-screen-recorder.enable = lib.mkDefault true;
        programs.gpu-screen-recorder.package = lib.mkDefault cfg.package.recorderPackage;
      })
      (lib.mkIf cfg.inputAutomation.enable {
        programs.ydotool.enable = lib.mkDefault true;
        environment.sessionVariables.YDOTOOL_SOCKET = lib.mkIf config.programs.ydotool.enable (
          lib.mkDefault "/run/ydotoold/socket" # programs.ydotool only sets login-shell variables
        );
      })
      (lib.mkIf cfg.tablet.enable {
        hardware.uinput.enable = lib.mkDefault true;
      })
      (lib.mkIf cfg.powerProfiles.enable { services.power-profiles-daemon.enable = lib.mkDefault true; })
      (lib.mkIf cfg.upower.enable { services.upower.enable = lib.mkDefault true; })
      (lib.mkIf cfg.brightness.enable {
        hardware.i2c.enable = lib.mkDefault true;
        services.udev.packages = [ pkgs.brightnessctl ];
      })
      {
        users.users = lib.genAttrs cfg.users (_: {
          extraGroups =
            lib.optional cfg.brightness.enable "video"
            ++ lib.optional (cfg.brightness.enable && config.hardware.i2c.enable) "i2c"
            ++ lib.optional (
              cfg.inputAutomation.enable && config.programs.ydotool.enable
            ) config.programs.ydotool.group
            ++ lib.optional (cfg.tablet.enable && config.hardware.uinput.enable) "uinput";
        });
      }
    ]
  );
}
