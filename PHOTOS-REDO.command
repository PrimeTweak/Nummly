#!/bin/bash
# Double-click this. It makes a new generation of the photos marked Redo on
# the review page, then of every photo made with an older engine. Nothing
# reaches the app: each new photo waits for PHOTOS-REVIEW.command.
cd "$(dirname "$0")"
PHOTOS_RUN=redo bash PHOTOS.command
