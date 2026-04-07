Level Pan 7.1.4 AU (MATLAB Audio Toolbox)
=========================================

Overview of all plugins in this tree: ../README.md

Files:
  LevelPan714Plugin.m              — audioPlugin (mono -> 12ch SMPTE)
  panningExhaustiveSubsetSearch.m  — copied from spatial-audio-demo/lib/level_pan/matlab
  refPanningContextBruteForce.m    — copied (same)

Validate:
  cd <this folder>
  matlab -batch "addpath(pwd); validateAudioPlugin LevelPan714Plugin"

Build AU (macOS, Xcode CLT; options BEFORE class name):
  matlab -batch "addpath(pwd); generateAudioPlugin -au -mac64universal -outdir ./build_au LevelPan714Plugin"

Install:
  cp -R build_au/LevelPan714Plugin.component ~/Library/Audio/Plug-Ins/Components/

Note: validateAudioPlugin warns that AUv3 (-auv3) is not for >2 ch; this build uses -au (Audio Unit).
