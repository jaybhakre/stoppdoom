import home from '../../readme-content/app_screenshots/pixel_frame_20261206_013237.png'
import tired from '../../readme-content/app_screenshots/pixel_frame_20261206_013229.png'
import exhausted from '../../readme-content/app_screenshots/pixel_frame_20261206_013249.png'
import overBudget from '../../readme-content/app_screenshots/pixel_frame_20261206_013259.png'
import island from '../../readme-content/app_screenshots/pixel_frame_20261206_025340.png'
import insights from '../../readme-content/app_screenshots/pixel_frame_20261206_023732.png'
import limits from '../../readme-content/app_screenshots/pixel_frame_20261206_023817.png'
import sounds from '../../readme-content/app_screenshots/pixel_frame_20261206_023647.png'
import time from '../../readme-content/app_screenshots/pixel_frame_20261206_023715.png'
import widgets from '../../readme-content/app_screenshots/pixel_frame_20261206_023839.png'

export const screenshots = [
  { src: home, title: 'Home', theme: 'Light', alt: 'Home with a sage mascot, daily view budget, and scrolling time' },
  { src: island, title: 'Doom Island', theme: 'Dark', alt: 'Expanded Doom Island over a Reel, showing the view count and session time' },
  { src: insights, title: 'Insights', theme: 'Light', alt: 'Daily scrolling chart and peak scrolling hour' },
  { src: limits, title: 'App time limits', theme: 'Light', alt: 'Time limits and Pause Points for selected Android apps' },
  { src: time, title: 'Time dashboard', theme: 'Light', alt: 'Completed years, time left today, and monthly calendar' },
  { src: widgets, title: 'Android widgets', theme: 'Dark', alt: 'Home screen widgets for videos, scrolling time, longest session, and time left today' },
  { src: sounds, title: 'Doom Sounds', theme: 'Light', alt: 'Sound cue, volume, and haptics settings' },
  { src: tired, title: 'Tired palette', theme: 'Light', alt: 'Home screen in yellow after using half the daily view budget' },
  { src: exhausted, title: 'Exhausted palette', theme: 'Light', alt: 'Home screen in purple as the daily budget runs low' },
  { src: overBudget, title: 'Over budget palette', theme: 'Light', alt: 'Home screen in pink after exceeding the daily view budget' },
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
