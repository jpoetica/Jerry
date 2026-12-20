#!/bin/bash
cd "$(dirname "$0")"
umask 077
exec .venv/bin/python -u remote12.py > Remote/service.log 2>&1
