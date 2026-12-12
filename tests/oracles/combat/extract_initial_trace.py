"""#82：独立Python合同转录的合成初始化算例；不是原程序运行观测。"""
import argparse
import json
from pathlib import Path
from extract_oracles import next_rng, terrain, ZH_SHA


def generate():
    seed = 42
    trace = []
    def draw(bound, tag):
        nonlocal seed
        before = seed
        seed, value = next_rng(seed, bound)
        trace.append({'tag': tag, 'bound': bound, 'before': before, 'after': seed, 'value': value})
        return value
    draw(50, 'combat.initial_order')
    draw(0, 'combat.initial_ammunition')
    draw(50, 'combat.initial_order')
    samples = [52] + [0] * 35
    expanded = terrain(samples, seed)
    for _ in range(expanded['draws']):
        draw(2, 'combat.terrain')
    assert seed == expanded['seed_after']
    wind = [1 + draw(8, 'combat.wind_strength'), draw(8, 'combat.wind_direction') * 5 // 7]
    tiles = expanded['tiles'][:]
    positions = []
    for side in range(2):
        x, y = 26, 24
        while tiles[y * 52 + x] & 224:
            x = 18 + draw(16, 'combat.deploy_flagship_x')
            y = 16 + draw(16, 'combat.deploy_flagship_y')
        positions.append([x, y])
        tiles[y * 52 + x] |= 32 << side
    assert positions[0] == [26, 24] and positions[1] != positions[0]
    return {'evidence_kind': 'synthetic_contract_transcription_not_original_execution',
            'source_sha256': ZH_SHA, 'source': '14A4D,14005..14222,1483B..149E3',
            'samples': samples, 'initial_seed': 42, 'trace': trace,
            'wind': wind, 'positions': positions, 'seed_after': seed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        raise FileExistsError(args.out)
    args.out.write_text(json.dumps(generate(), ensure_ascii=False, indent=2, sort_keys=True)+'\n', encoding='utf-8')


if __name__ == '__main__':
    main()
