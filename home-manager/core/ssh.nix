{ lib, ... }:
{
  programs.ssh.matchBlocks = {
    "*" = {
      forwardAgent = false;
      addKeysToAgent = "no";
      compression = true;
      serverAliveInterval = 0;
      serverAliveCountMax = 3;
      hashKnownHosts = false;
      userKnownHostsFile = "~/.ssh/known_hosts";
      controlMaster = "no";
      controlPath = "~/.ssh/master-%r@%n:%p";
      controlPersist = "no";
      setEnv.TERM = "xterm-256color";
    };
    foo = lib.hm.dag.entryBefore [ "github.com" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git";
    };
    bar = lib.hm.dag.entryBefore [ "git.disroot.org" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git-disroot";
    };
    pizza = lib.hm.dag.entryBefore [ "git.pak.aacademy" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git-pak";
    };
    one_monkey = lib.hm.dag.entryBefore [ "git.pak.academy" ] {
      PreferredAuthentications = "publickey";
      Host = "100.64.0.10"; # 72.60.211.15
      IdentitiesOnly = "yes";
      User = "derpy";
      forwardAgent = true;
      #IdentityFile = "~/.ssh/git-disroot";
    };
  };
  home.persistence."/persist" = {
    directories = [
      ".ssh"
    ];
    files = [
    ];
  };
}
