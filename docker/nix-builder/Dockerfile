FROM docker.io/nixos/nix:latest

# Install sshd + cloudflared into the root nix profile.
# Pinned channel for reproducibility; bump the URL to update.
RUN nix-channel --add https://nixos.org/channels/nixos-25.05 nixpkgs \
 && nix-channel --update \
 && nix-env -iA nixpkgs.openssh nixpkgs.cloudflared nixpkgs.gnused \
 && nix-collect-garbage -d \
 && mkdir -p /run/sshd /root/.ssh /builder-state \
 && chmod 700 /root/.ssh

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Bake stellar's builder pubkey so the run command needs no key typing.
# (Recreate-time $BUILDER_SSH_PUBKEY still overrides this.)
ARG BUILDER_SSH_PUBKEY=""
RUN if [ -n "$BUILDER_SSH_PUBKEY" ]; then \
      printf '%s\n' "$BUILDER_SSH_PUBKEY" > /root/.ssh/authorized_keys && \
      chmod 600 /root/.ssh/authorized_keys; \
    fi

VOLUME /builder-state
EXPOSE 22

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
