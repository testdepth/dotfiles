{ ... }:

let
  github = identity: {
    HostName = "github.com";
    User = "git";
    IdentityFile = "~/.ssh/${identity}";
    IdentitiesOnly = "yes";
  };
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "github.com-personal" = github "github-personal";
      "github.com-apc" = github "github-apc";
      "github.com" = github "github-rb";
      "github.com-rb" = github "github-rb"; # older clones use this alias
    };
  };
}
