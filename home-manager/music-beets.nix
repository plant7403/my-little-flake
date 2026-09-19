{ pkgs, ... }:
{
  # MusicBrainz re-tag for ~/Music/Library (issue my-little-flake-y6v).
  # Flat library (~1191 files): tags fixed in place, files never moved/copied.
  # Sampled 2026-09-16: mp3s carry YouTube junk (description/synopsis/purl/
  # youtube comment/encoder Lavf), opus tags empty {}.
  home.packages = with pkgs; [
    chromaprint # fpcalc for beets chroma plugin (fingerprint matches on empty tags)
  ];

  programs.beets = {
    enable = true;
    package = pkgs.beets;
    settings = {
      directory = "/home/inti/Music/Library";
      library = "/home/inti/.config/beets/library.db";
      import = {
        copy = false;
        move = false;
        write = true;
        autotag = true;
        timid = true; # cautious matching; ambiguous albums ask, never guess-silently
        quiet = false;
        log = "/home/inti/.config/beets/import.log";
      };
      plugins = [
        "fetchart"
        "embedart"
        "scrub"
        "zero"
        "mbsync"
        "missing"
        "duplicates"
        "chroma"
        "info"
      ];
      scrub.auto = true; # drop unknown junk frames (e.g. YouTube blobs) on import
      zero = {
        # NOTE: no `fields` list — description/synopsis/purl are non-standard
        # frames beets-zero rejects ("invalid field"); scrub.auto above
        # strips every frame beets doesn't manage, which removes them.
        # Strip YouTube-URL comments, keep genuine comments.
        comments = [ "https://www.youtube.com/*" ];
        update_database = true;
      };
      fetchart.auto = true;
      embedart.auto = true;
      # Keep the existing flat layout ("Artist - Title.mp3",
      # "NN. Artist - Album - Title.opus"); beets writes tags only.
      paths = { };
    };
  };

  home.persistence."/persist" = {
    directories = [ ".config/beets" ];
  };
}
