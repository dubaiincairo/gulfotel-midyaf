# The new Midyaf: the same Chatwoot version the source runs on, with the same files in the same places. No front end is rebuilt.
#   docker build -t <name> suite
# -ce = the same version without Chatwoot's paid parts; nothing here uses them.
FROM chatwoot/chatwoot:v4.19.0-ce AS chatwoot

# Its script and style files, packed small once (pack/pack.mjs). Done again only when the Chatwoot version changes.
FROM node:22.22.0-alpine AS packed
COPY --from=chatwoot /app/public/vite /in
COPY pack/pack.mjs /
RUN node /pack.mjs /in /out

FROM chatwoot
COPY --from=packed /out /app/public/vite
COPY app/ /app/
