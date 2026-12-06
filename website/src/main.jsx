import { useEffect, useRef, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { motion, MotionConfig, useReducedMotion } from 'motion/react'
import {
  AudioLines, ChartNoAxesColumn, ChevronDown, Clock3, Download,
  Focus, Github, Layers3, ShieldCheck, SlidersHorizontal, Sprout, X,
} from 'lucide-react'
import mascot from '../../assets/icon/appicon.png'
import interLicense from '../../assets/fonts/OFL.txt?url'
import { heroScreenshots, links, roadmap, screenshots } from './content.js'
import { getLatestApk, releasesPage, repository } from './releases.js'
import './styles.css'

const features = [
  { icon: ChartNoAxesColumn, title: 'See where your time goes', copy: 'Track Instagram Reels and YouTube Shorts. Explore daily, weekly, and monthly insights for each feed.' },
  { icon: Layers3, title: 'Doom Island', copy: 'See your count, remaining budget, and session time over the feed, with a mascot that reacts as you scroll.' },
  { icon: SlidersHorizontal, title: 'Set your own limits', copy: 'Give each feed a daily scrolling budget and set time limits for selected apps.' },
  { icon: Focus, title: 'Pause with intention', copy: 'Add Pause Points on entry or during use. Take a moment for a guided breath or another short exercise.' },
  { icon: AudioLines, title: 'Make the cue yours', copy: 'Choose a bundled Doom Sound, import your own audio, or add haptics in Discipline mode.' },
  { icon: Clock3, title: 'See time differently', copy: 'See your day, month, year, and optional completed years. Pin your scrolling stats or countdown to your home screen.' },
]

function Brand() {
  return <a className="brand" href="#top"><img src={mascot} width="40" height="40" alt="" /><span>stoppdoom.</span></a>
}

function DownloadLink({ apk }) {
  return (
    <a className="button" href={apk || releasesPage}>
      <Download size={19} aria-hidden="true" />
      Download for Android
    </a>
  )
}

function GitHubLink() {
  return <a className="icon-link" href={repository}><Github size={18} aria-hidden="true" /><span>GitHub</span></a>
}

function SectionHeading({ label, title, children }) {
  return <header className="section-heading"><p className="eyebrow">{label}</p><h2>{title}</h2>{children}</header>
}

function Screenshot({ shot, eager = false }) {
  return <img src={shot.src} width="607" height="1080" alt={shot.alt} loading={eager ? 'eager' : 'lazy'} decoding="async" />
}

function Hero({ apk }) {
  const reducedMotion = useReducedMotion()
  return (
    <section className="shell hero">
      <motion.div className="hero-copy" initial={reducedMotion ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.42, ease: 'easeOut' }}>
        <p className="eyebrow release"><Sprout size={16} aria-hidden="true" /> Android <span aria-hidden="true">/</span> v1.0.0 Beta</p>
        <h1>Your feed is infinite.<br className="hero-break" /> <span>Your time isn’t.</span></h1>
        <p className="hero-description">See how much you scroll on Reels and Shorts, set your own limits, and take a mindful break when you need one.</p>
        <div className="hero-actions flex flex-wrap items-center gap-4">
          <DownloadLink apk={apk} />
          <a className="text-link" href="#features">Explore features</a>
        </div>
        <p className="hero-meta">Free for Android 7.0+ · Works offline</p>
      </motion.div>
      <motion.figure className="hero-visual" initial={reducedMotion ? false : { opacity: 0, y: 12 }}
        animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.52, ease: 'easeOut' }}>
        <div className="hero-screens">
          {heroScreenshots.map((shot) => <Screenshot key={shot.src} shot={shot} eager />)}
        </div>
        <figcaption>{heroScreenshots.map((shot) => <span key={shot.src}>{shot.caption}</span>)}</figcaption>
      </motion.figure>
    </section>
  )
}

function Gallery() {
  const [view, setView] = useState(null)
  const dialog = useRef(null)
  const trigger = useRef(null)

  useEffect(() => {
    if (view && dialog.current && !dialog.current.open) dialog.current.showModal()
  }, [view])

  function closeImage() {
    setView(null)
    trigger.current?.focus()
  }

  return (
    <section className="shell section" id="screenshots" aria-labelledby="gallery-title">
      <header className="section-heading">
        <p className="eyebrow">Screenshots</p>
        <h2 id="gallery-title">A closer look.</h2>
      </header>
      <div className="gallery-grid">
        {screenshots.map((shot) => (
          <figure className="gallery-card" key={shot.src}>
            <button className="gallery-image" type="button" aria-label={`Enlarge ${shot.title}`}
              onClick={(event) => { trigger.current = event.currentTarget; setView(shot) }}>
              <Screenshot shot={shot} />
            </button>
            <figcaption>{shot.title}</figcaption>
          </figure>
        ))}
      </div>
      <dialog ref={dialog} className="viewer" aria-labelledby="viewer-title" onClose={closeImage}
        onClick={(event) => { if (event.target === event.currentTarget) event.currentTarget.close() }}>
        {view && (
          <div className="viewer-inner">
            <header className="flex items-center justify-between gap-4">
              <h3 id="viewer-title">{view.title}</h3>
              <button type="button" onClick={() => dialog.current.close()} aria-label="Close screenshot"><X size={22} /></button>
            </header>
            <Screenshot shot={view} eager />
          </div>
        )}
      </dialog>
    </section>
  )
}

function Install({ apk }) {
  return (
    <section className="shell section install" id="install">
      <SectionHeading label="Installation" title="Set up Stoppdoom.">
        <p>Android 7.0 or later. Use the signed APK from GitHub Releases.</p>
      </SectionHeading>

      <div className="install-methods">
        <div className="install-panel">
          <h3>Install on your phone</h3>
          <p>Download the signed APK on your Android device. Open it and follow Android’s install prompt.</p>
          <DownloadLink apk={apk} />
        </div>
        <details className="install-panel install-expand">
          <summary>Installation via ADB <ChevronDown size={20} aria-hidden="true" /></summary>
          <ol>
            <li>Download and extract <a className="text-link" href={links.platformTools}>Android SDK Platform Tools</a>. Put the signed APK in the extracted <code>platform-tools</code> folder.</li>
            <li>Enable Developer options and USB debugging. Connect and unlock your phone, then approve the debugging prompt for your computer. <a className="text-link" href={links.adb}>Android’s ADB guide</a></li>
            <li>Open a terminal in <code>platform-tools</code>. Run the first command and confirm your phone is listed as <code>device</code>, then run the second command to install. If you downloaded a newer APK, use its filename.</li>
          </ol>
          <div className="install-commands">
            <div>
              <h4>Windows PowerShell</h4>
              <pre><code>{String.raw`.\adb.exe devices
.\adb.exe install -r Stoppdoom-1.0.0-beta.2.apk`}</code></pre>
            </div>
            <div>
              <h4>Linux and macOS</h4>
              <pre><code>{`./adb devices
./adb install -r Stoppdoom-1.0.0-beta.2.apk`}</code></pre>
            </div>
          </div>
          <p>If ADB is already on your <code>PATH</code>, use <code>adb devices</code> and <code>adb install -r Stoppdoom-1.0.0-beta.2.apk</code> from the folder containing the APK.</p>
          <p><strong>After installation, turn off USB debugging.</strong></p>
        </details>
      </div>

      <div className="install-panel setup-panel">
        <h3>First-time setup</h3>
        <p>Android restricts sensitive permissions for some sideloaded apps as a security precaution. Stoppdoom uses Accessibility to count short-form video views and display interventions you configure.</p>
        <details className="install-expand restricted-settings">
          <summary>If Android restricts Accessibility <ChevronDown size={20} aria-hidden="true" /></summary>
          <p>After installing and before opening Stoppdoom, follow these steps. Menu names can vary by Android version and manufacturer. Skip this section if Accessibility is already available.</p>
          <ol>
            <li>Open <strong>Settings → Apps → See all apps</strong>.</li>
            <li>Select <strong>Stoppdoom</strong>.</li>
            <li>Tap the <strong>three-dot menu</strong> in the top-right corner.</li>
            <li>Select <strong>Allow restricted settings</strong> and authenticate if prompted.</li>
          </ol>
          <p><a className="text-link" href={links.restrictedSettings}>Android’s guide to restricted settings</a></p>
        </details>
        <p>Open Stoppdoom and start onboarding. If you agree to the Accessibility disclosure, enable the service in Android Settings and return to finish setup. Usage Access is optional and separate, for app time measurement and limits.</p>
        <p>Keep Play Protect enabled. A Play Protect appeal is pending. <a className="text-link" href={`${import.meta.env.BASE_URL}privacy/`}>Stoppdoom privacy policy</a></p>
      </div>
      <p className="install-note">Replacing a debug build? Export any history you want to keep before uninstalling it.</p>
    </section>
  )
}

function App() {
  const [apk, setApk] = useState(null)

  useEffect(() => {
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), 8000)
    getLatestApk({ signal: controller.signal })
      .then((url) => { if (!controller.signal.aborted) setApk(url) })
      .catch(() => { /* The Releases page stays available when the API fails. */ })
      .finally(() => clearTimeout(timer))
    return () => {
      clearTimeout(timer)
      controller.abort()
    }
  }, [])

  return (
    <MotionConfig reducedMotion="user">
      <a className="skip-link" href="#main">Skip to content</a>
      <header className="site-header" id="top">
        <nav className="shell nav" aria-label="Main navigation"><Brand /><GitHubLink /></nav>
      </header>

      <main id="main">
        <Hero apk={apk} />

        <section id="features" className="shell section">
          <SectionHeading label="Features" title="Control the scroll, not the app." />
          <div className="feature-grid">
            {features.map(({ icon: Icon, title, copy }) => (
              <article key={title}><span className="feature-icon"><Icon size={21} aria-hidden="true" /></span><h3>{title}</h3><p>{copy}</p></article>
            ))}
          </div>
        </section>

        <Gallery />

        <section className="shell section" id="privacy">
          <div className="privacy-card">
            <ShieldCheck size={36} strokeWidth={1.6} aria-hidden="true" />
            <SectionHeading label="Privacy" title="Your activity stays yours.">
              <p>Stoppdoom works offline, with no account, ads, or cloud tracking. Your history and settings stay on your device. Export a CSV or reset your history anytime in Data &amp; privacy.</p>
            </SectionHeading>
          </div>
        </section>

        <Install apk={apk} />

        <section className="shell section beta-grid">
          <div id="beta">
            <SectionHeading label="Beta notes" title="Known limitations." />
            <div className="issues">
              <details><summary>Counts can vary <ChevronDown size={18} aria-hidden="true" /></summary><p>Reels and Shorts can be undercounted or overcounted. Accuracy depends on the app version, Android version, and device.</p></details>
              <details><summary>YouTube Picture-in-Picture <ChevronDown size={18} aria-hidden="true" /></summary><p>PiP can interfere with Pause Points. Turn off YouTube’s PiP permission in Android Settings if this happens. <a className="text-link" href={links.pip}>YouTube’s PiP guide</a></p></details>
              <details><summary>Layout and animation <ChevronDown size={18} aria-hidden="true" /></summary><p>Minor layout or animation glitches may occur on some devices. <a className="text-link" href={links.feedback}>Report an issue</a></p></details>
            </div>
          </div>
          <div id="roadmap">
            <SectionHeading label="Roadmap" title="What’s next."><p>Priorities may change based on community feedback.</p></SectionHeading>
            <ul className="roadmap">{roadmap.map((item) => <li key={item}>{item}</li>)}</ul>
          </div>
        </section>
      </main>

      <footer className="site-footer" id="project">
        <div className="shell footer">
          <div><Brand /><p>Free for Android.</p></div>
          <nav aria-label="Footer" className="footer-links">
            <a href={links.feedback}>Feedback</a><a href={links.coffee}>Buy me a coffee</a><a href={links.chai}>Support in India</a>
            <a href={repository}>GitHub</a>
            <a href={`${import.meta.env.BASE_URL}privacy/`}>Privacy policy</a>
            <a href={interLicense}>Font license</a>
          </nav>
        </div>
      </footer>
    </MotionConfig>
  )
}

createRoot(document.getElementById('root')).render(<App />)
