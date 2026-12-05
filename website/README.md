# Stoppdoom website

Use Node.js 22.12 or later. From this directory:

```sh
npm ci
npm run dev
npm run build
npm run preview
```

The site imports screenshots, the app icon, and Inter directly from the parent repository. Vite packages them into `dist/` with paths relative to the deployment. Product copy follows the root README.

The download buttons look up published releases for `jaybhakre/stoppdoom` through the public GitHub API. They include pre-releases and fall back to the repository’s Releases page if the API is unavailable or no APK is published.

To publish, select **GitHub Actions** as the repository’s Pages source, then manually run **Deploy Stoppdoom website** from `main`. The workflow uses the Pages base path. The Pages artifact contains only `website/dist/`.
