{ lib }:
let
  inherit (lib) mkOption types;
in
{
  relayUrl = mkOption {
    type = types.nullOr types.str;
    default = null;
    description = "Default T3 Connect relay URL for T3 Connect. Null leaves upstream defaults in effect.";
  };

  clerkPublishableKey = mkOption {
    type = types.nullOr types.str;
    default = null;
    description = "Default Clerk publishable key for T3 Connect.";
  };

  clerkOauthClientId = mkOption {
    type = types.nullOr types.str;
    default = null;
    description = "Default public Clerk OAuth client ID for T3 Connect CLI sign-in.";
  };
}
