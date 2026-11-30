# hirebuddha.com as a container, for the shared FluidBuddha Azure VM
# (docs/deployment/README.md).
#
# NEXT_PUBLIC_* values are compiled into the JavaScript, so they are build
# arguments, not runtime settings:
#   docker build --build-arg NEXT_PUBLIC_FB_KEY=fbk_... -t hirebuddha-website .
# Runtime settings (SMTP for the contact form) come from /opt/hirebuddha/web.env
# on the VM, which deploy/azure-vm/hirebuddha-deploy renders.
#
# The image also carries deploy/azure-vm/ under /deploy, so the VM needs only
# the image to deploy a release (the same pattern as FluidBuddha's release
# bundle).
FROM node:24-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

FROM node:24-alpine AS build
WORKDIR /app
ARG NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS=wss://gateway.fluidbuddha.com
ARG NEXT_PUBLIC_FB_KEY=
ARG NEXT_PUBLIC_FB_INTELLIGENCE=extreme
ARG NEXT_PUBLIC_FB_DESIGN=level3
ENV NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS=$NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS \
    NEXT_PUBLIC_FB_KEY=$NEXT_PUBLIC_FB_KEY \
    NEXT_PUBLIC_FB_INTELLIGENCE=$NEXT_PUBLIC_FB_INTELLIGENCE \
    NEXT_PUBLIC_FB_DESIGN=$NEXT_PUBLIC_FB_DESIGN \
    NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules ./node_modules
COPY . .
RUN npm run build

FROM node:24-alpine
WORKDIR /app
ARG GIT_SHA=unknown
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 PORT=3000 HOSTNAME=0.0.0.0 \
    NODE_OPTIONS=--max-old-space-size=320 HB_VERSION=$GIT_SHA
LABEL org.opencontainers.image.title="hirebuddha-website" \
      org.opencontainers.image.revision=$GIT_SHA
RUN addgroup -S app && adduser -S app -G app
COPY --from=build --chown=app:app /app/.next/standalone ./
COPY --from=build --chown=app:app /app/.next/static ./.next/static
COPY --from=build --chown=app:app /app/public ./public
COPY deploy/azure-vm /deploy
USER app
EXPOSE 3000
HEALTHCHECK --interval=15s --timeout=4s --start-period=20s --retries=5 \
  CMD wget -qO- http://127.0.0.1:3000/robots.txt >/dev/null || exit 1
CMD ["node", "server.js"]
