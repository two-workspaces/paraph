# Paraph from its official image, pinned, with a thin start script for Railway.
# Bump the tag to upgrade. Paraph runs its database migrations on boot, and an older version
# may not open the database afterwards, so read the release notes first.
FROM ghcr.io/mr-karan/paraph:v0.3.4

# Railway volumes belong to root: the start script hands /data to Paraph's own user (10001)
# and runs Paraph as that user.
USER root
COPY --chmod=0755 railway/entrypoint.sh /usr/local/bin/railway-entrypoint
COPY --chmod=0755 railway/notice.pl /usr/local/bin/railway-notice
COPY --chmod=0755 railway/log.pl /usr/local/bin/railway-log

ENTRYPOINT ["railway-entrypoint"]
CMD []
