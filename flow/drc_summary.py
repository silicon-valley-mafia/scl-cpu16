#!/usr/bin/env python3
# drc_summary.py -- count KLayout report-db items per rule category
import sys, re, collections
txt = open(sys.argv[1]).read()
cats = re.findall(r"<item>\s*(?:<tags>.*?</tags>\s*)?<category>'?([^<']+)'?</category>", txt, re.S)
c = collections.Counter(cats)
print("TOTAL_VIOLATIONS", sum(c.values()))
for k, v in sorted(c.items()):
    print(f"{k:40s} {v}")
