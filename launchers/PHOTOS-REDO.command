#!/bin/bash
# Double-click this. It makes a new generation of the photos marked Redo on
# the review page, then of every photo made with another model than the one
# selected in Draw Things (or with one never recorded). Nothing
# reaches the app: each new photo waits for PHOTOS-REVIEW.command.
cd "$(dirname "$0")/.."
PHOTOS_RUN=redo bash launchers/PHOTOS.command
