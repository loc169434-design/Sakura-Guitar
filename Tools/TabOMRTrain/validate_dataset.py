"""Validate generated TAB annotations before training (requires Pillow)."""
import collections
import json
import math
import pathlib
import sys
from PIL import Image

root = pathlib.Path(sys.argv[1]).resolve()
source_sets = []
report = {}
for split in ('train', 'validation'):
    folder = root / split
    items = json.loads((folder / 'annotations.json').read_text())
    if not items or not items[0]['annotations']:
        raise ValueError(f'{split}: Create ML needs a labelled first record to infer schema')
    sources, images, counts = set(), set(), collections.Counter()
    negatives = 0
    for item in items:
        name = item['image']
        if pathlib.Path(name).name != name or name in images:
            raise ValueError(f'{split}: invalid/duplicate image name {name}')
        images.add(name)
        sources.add(name.rsplit('_', 1)[0])
        negatives += not item['annotations']
        with Image.open(folder / name) as image:
            width, height = image.size
            image.verify()
        for annotation in item['annotations']:
            box = annotation['coordinates']
            x, y, w, h = (box[k] for k in ('x', 'y', 'width', 'height'))
            if not all(math.isfinite(v) for v in (x, y, w, h)) or w <= 0 or h <= 0:
                raise ValueError(f'{split}/{name}: invalid box {box}')
            if min(x - w / 2, y - h / 2) < -1e-6 or x + w / 2 > width + 1e-6 or y + h / 2 > height + 1e-6:
                raise ValueError(f'{split}/{name}: box outside image {box}')
            counts[annotation['label']] += 1
    source_sets.append(sources)
    report[split] = dict(images=len(images), sources=len(sources), negativeImages=negatives, labels=dict(counts))
if source_sets[0] & source_sets[1]:
    raise ValueError('Source strips leaked between train and validation')
if set(report['train']['labels']) != set(report['validation']['labels']):
    raise ValueError('Train/validation label sets differ')
report['sourceLeakage'] = False
(root / 'validation-report.json').write_text(json.dumps(report, indent=2, sort_keys=True))
print(json.dumps(report, indent=2, sort_keys=True))
