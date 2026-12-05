import home from '../../readme-content/app_screenshots/pixel_frame_20261206_013237.png'
import tired from '../../readme-content/app_screenshots/pixel_frame_20261206_013229.png'
import exhausted from '../../readme-content/app_screenshots/pixel_frame_20261206_013249.png'
import overBudget from '../../readme-content/app_screenshots/pixel_frame_20261206_013259.png'
import island from '../../readme-content/app_screenshots/pixel_frame_20261206_025340.png'
import widgets from '../../readme-content/app_screenshots/pixel_frame_20261206_023839.png'
import insights from '../../readme-content/app_screenshots/pixel_frame_20261206_023732.png'
import limits from '../../readme-content/app_screenshots/pixel_frame_20261206_023817.png'
import time from '../../readme-content/app_screenshots/pixel_frame_20261206_023715.png'
import sounds from '../../readme-content/app_screenshots/pixel_frame_20261206_023647.png'

const sageHome = { src: home, title: 'Sage palette', alt: 'Home with a sage mascot, daily view budget, and scrolling time' }
const purpleHome = { src: exhausted, title: 'Exhausted palette', alt: 'Home screen in purple as the daily budget runs low' }

export const heroScreenshots = [
  { ...sageHome, caption: 'Daily overview · Sage' },
  { ...purpleHome, caption: 'Daily overview · Purple' },
]

export const screenshots = [
  sageHome,
  { src: tired, title: 'Tired palette', alt: 'Home screen in yellow after using half the daily view budget' },
  purpleHome,
  { src: overBudget, title: 'Over budget palette', alt: 'Home screen in pink after exceeding the daily view budget' },
  { src: island, title: 'Doom Island', alt: 'Expanded Doom Island over a Reel, showing the view count and session time' },
  { src: widgets, title: 'Android widgets', alt: 'Home screen widgets for videos, scrolling time, longest session, and time left today' },
  { src: insights, title: 'Insights', alt: 'Daily scrolling chart and peak scrolling hour' },
  { src: limits, title: 'App time limits', alt: 'Time limits and Pause Points for selected Android apps' },
  { src: time, title: 'Time dashboard', alt: 'Completed years, time remaining today, and monthly calendar' },
  { src: sounds, title: 'Doom Sounds', alt: 'Sound cue, volume, and haptics settings' },
]

export const links = {
  feedback: 'https://tally.so/r/ArL1Ky',
  coffee: 'https://buymeacoffee.com/stoppdoom',
  chai: 'https://kulhad.co/stoppdoom',
  pip: 'https://support.google.com/youtube/answer/7552722',
}

export const steps = [
  ['Install the APK', 'Open the signed APK on Android 7.0 or later and follow the install prompt.'],
  ['Enable Accessibility', 'In Stoppdoom’s setup, enable its Accessibility service to detect Reels and Shorts and show overlays and pauses.'],
  ['Choose what to track', 'Select your feeds and budgets. Grant optional Usage Access for app time limits, then confirm tracking is active on Home.'],
]

export const roadmap = [
  'More customizable home-screen widgets',
  'Additional short-form video platforms',
  'Daily app opening limits',
  'More mindfulness exercises and Pause Points',
  'Advanced insights and weekly summaries',
  'Additional personalization options',
  'Better tracking accuracy and device compatibility',
  'Multilingual support',
  'F-Droid availability',
]
