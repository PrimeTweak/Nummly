#!/bin/bash
# Double-click this. It photographs the ten recipes of
# generation/photo-trial.json with the model selected in Draw Things. Run it
# once per model, then compare in the Trial tab of PHOTOS-REVIEW.command.
# Nothing reaches the app: each new photo waits for the review page.
cd "$(dirname "$0")/.."
PHOTOS_RUN=trial bash launchers/PHOTOS.command
