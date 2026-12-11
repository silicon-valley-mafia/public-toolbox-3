# STORE ZIP Parts

This directory contains ZIP archives split into binary parts for transport through systems with a 1 MB file-fetch limit.

- Each source file was archived as ZIP with 7-Zip's explicit Copy/STORE method (-mm=Copy -mx=0); no compression is performed.
- Each part is at most 950000 bytes.
- MANIFEST.csv records original paths and sizes, original SHA-256, archive SHA-256, and each part's size and SHA-256.
- Part names are ordered as .part0001, .part0002, and so on.
- To reconstruct an archive, concatenate its part files in ascending part-number order, then test/extract the resulting ZIP with 7-Zip.
- The source files in the repository are not deleted or modified by this script.

Generated on: 2026-11-18 00:39:03 +05:30
Source repository: T:/temp/repos/artifacts-5
Files processed: 114
Parts generated: 1415
Total part data: 700.32 MiB
