#!/usr/bin/env bash
# Process the queue right now, out loud. This is the manual nightly run.
exec "$(dirname "$0")/hub/run_pipeline.sh" --verbose
