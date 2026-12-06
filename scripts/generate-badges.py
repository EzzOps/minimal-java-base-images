#!/usr/bin/env python3
"""Generate dynamic vulnerability badges from Trivy SARIF results.

Parses trivy-*.sarif files, counts vulnerabilities by severity,
and writes SVG badge files to badges/ for shields.io-style display.
"""

import glob
import json
import os
import sys


SEVERITY_ORDER = ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"]
SEVERITY_COLORS = {
    "CRITICAL": "red",
    "HIGH": "orange",
    "MEDIUM": "yellow",
    "LOW": "blue",
    "UNKNOWN": "lightgrey",
}


def svg_badge(subject, status, color):
    """Return an SVG string in shields.io flat style."""
    # Shield dimensions
    subject_width = len(subject) * 6.5 + 10
    status_width = len(status) * 6.5 + 10
    total_width = subject_width + status_width + 4

    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{total_width:.0f}" height="20" role="img" aria-label="{subject}: {status}">
  <title>{subject}: {status}</title>
  <linearGradient id="s" x2="0" y2="100%">
    <stop offset="0" stop-color="#bbb" stop-opacity=".1"/>
    <stop offset="1" stop-opacity=".1"/>
  </linearGradient>
  <mask id="r">
    <rect width="{total_width:.0f}" height="20" rx="3" fill="#fff"/>
  </mask>
  <g mask="url(#r)">
    <rect width="{subject_width + 3:.0f}" height="20" fill="#555"/>
    <rect x="{subject_width + 3:.0f}" width="{status_width + 1:.0f}" height="20" fill="{color}"/>
    <rect width="{total_width:.0f}" height="20" fill="url(#s)"/>
  </g>
  <g fill="#fff" text-anchor="middle" font-family="Verdana,DejaVu Sans,sans-serif" font-size="11">
    <text x="{subject_width / 2:.0f}" y="15" fill="#010101" fill-opacity=".3">{subject}</text>
    <text x="{subject_width + status_width / 2 + 3:.0f}" y="15" fill="#010101" fill-opacity=".3">{status}</text>
  </g>
</svg>'''
    return svg


def parse_sarif(sarif_path):
    """Parse a Trivy SARIF file and return vulnerability counts by severity."""
    counts = {s: 0 for s in SEVERITY_ORDER}
    try:
        with open(sarif_path) as f:
            data = json.load(f)
    except (FileNotFoundError, json.JSONDecodeError) as e:
        print(f"Warning: could not parse {sarif_path}: {e}", file=sys.stderr)
        return counts

    for run in data.get("runs", []):
        for result in run.get("results", []):
            # Trivy puts severity in rule properties or level
            level = result.get("level", "").upper()
            if level in SEVERITY_ORDER:
                counts[level] += 1
            # Also check rule properties
            rule = result.get("rule", {})
            props = rule.get("properties", {})
            severity = props.get("security-severity", "")
            if severity:
                try:
                    sev_num = float(severity)
                    if sev_num >= 9:
                        sev = "CRITICAL"
                    elif sev_num >= 7:
                        sev = "HIGH"
                    elif sev_num >= 4:
                        sev = "MEDIUM"
                    else:
                        sev = "LOW"
                    counts[sev] += 1
                except ValueError:
                    pass
    return counts


def main():
    sarif_files = sorted(glob.glob("trivy-*.sarif"))
    if not sarif_files:
        print("No trivy-*.sarif files found", file=sys.stderr)
        sys.exit(1)

    total_counts = {s: 0 for s in SEVERITY_ORDER}
    for sf in sarif_files:
        counts = parse_sarif(sf)
        for s in SEVERITY_ORDER:
            total_counts[s] += counts[s]

    total = sum(total_counts.values())
    highest = next((s for s in SEVERITY_ORDER if total_counts[s] > 0), "CLEAN")
    color = "brightgreen" if highest == "CLEAN" else SEVERITY_COLORS.get(highest, "grey")

    os.makedirs("badges", exist_ok=True)

    # Main vulnerability badge
    badge = svg_badge("vulnerabilities", str(total), color)
    with open("badges/vulnerabilities.svg", "w") as f:
        f.write(badge)

    # Last scanned badge (today's date)
    from datetime import datetime, timezone
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    badge = svg_badge("last scanned", today, "blue")
    with open("badges/last-scanned.svg", "w") as f:
        f.write(badge)

    # Per-severity badges
    for sev in SEVERITY_ORDER:
        if total_counts[sev] > 0:
            badge = svg_badge(sev.lower(), str(total_counts[sev]), SEVERITY_COLORS[sev])
            with open(f"badges/vuln-{sev.lower()}.svg", "w") as f:
                f.write(badge)

    print(f"Total vulnerabilities: {total} (highest: {highest})")
    print(f"Badges written to badges/")
    return total


if __name__ == "__main__":
    sys.exit(main())
