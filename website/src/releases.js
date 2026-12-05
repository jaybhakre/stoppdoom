const repositoryPath = 'jaybhakre/stoppdoom'

export const repository = `https://github.com/${repositoryPath}`
export const releasesPage = `${repository}/releases`
const releasesApi = `https://api.github.com/repos/${repositoryPath}/releases`

function apkDownload(asset) {
  if (typeof asset?.name !== 'string' || !/\.apk$/i.test(asset.name) || asset.state !== 'uploaded') return null
  try {
    const url = new URL(asset.browser_download_url)
    return url.origin === 'https://github.com' &&
      url.pathname.toLowerCase().startsWith(`/${repositoryPath}/releases/download/`) &&
      !url.username && !url.password ? url.href : null
  } catch {
    return null
  }
}

export async function getLatestApk({ signal, request = fetch } = {}) {
  const pageSize = 100
  let latest = null

  for (let page = 1; ; page++) {
    const response = await request(`${releasesApi}?per_page=${pageSize}&page=${page}`, {
      headers: { Accept: 'application/vnd.github+json' },
      signal,
    })
    if (!response.ok) throw new Error('GitHub Releases is unavailable')

    const releases = await response.json()
    if (!Array.isArray(releases)) throw new Error('Unexpected GitHub Releases response')
    for (const release of releases) {
      const published = Date.parse(release?.published_at)
      if (release?.draft || !Number.isFinite(published) || published <= (latest?.published ?? -Infinity)) continue
      const apk = Array.isArray(release.assets) ? release.assets.map(apkDownload).find(Boolean) : null
      if (apk) latest = { published, apk }
    }

    if (!/rel="next"/.test(response.headers.get('Link') ?? '')) return latest?.apk ?? null
  }
}
