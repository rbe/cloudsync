# The image of cloudsync: the official rclone image, bash, and the script that
# make build tested. The Containerfile compiles nothing. make image copies
# build/dist to dist/ in the build context.
# The rclone version is pinned. Raise it with r-component-upgrade.
ARG RCLONE_IMAGE=docker.io/rclone/rclone:1.76.1
FROM ${RCLONE_IMAGE}

# bash runs the script. tzdata lets TZ of the launcher set the time zone.
RUN apk add --no-cache bash tzdata

COPY --chmod=755 dist/cloudsync /usr/local/bin/cloudsync
COPY dist/examples /usr/share/cloudsync/examples

ENV CLOUDSYNC_CONTAINER=1 \
    CLOUDSYNC_EXAMPLES_DIR=/usr/share/cloudsync/examples

ENTRYPOINT ["cloudsync"]
