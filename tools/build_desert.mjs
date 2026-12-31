// First half of making the props and the ground of the desert road: copies the pictures of the downloads into the project.
// The same as tools/build_models.py and tools/build_photos.py do for the city, but with Node.js and ImageMagick.
//   node tools/build_desert.mjs <downloads>
// Then import the project, run tools/build_models.gd for the names in its table, and import once more.
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const root = process.argv[2]
const assets = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'assets')
const LARGE = /boulder|cliff|covered_car|quiver_tree/
const SKIP = /quiver_tree_01|_spec|_alpha|speakers/
const LEAVES = ['shrub_02', 'wild_rooibos_bush'] // cut out along their own mask
const GROUND = { gravelly_sand: 'sand', rock_face_03: 'mesa' }
const settings = (file, normal, leaves) => `[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/${file}"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map=${normal ? 1 : 0}\nmipmaps/generate=true\nmipmaps/preserve_alpha_test_coverage=${leaves}\nmipmaps/alpha_test_threshold=0.4\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n`

let made = 0
function put(from, file, size, mask) {
	const to = path.join(assets, file)
	const args = mask ? [from, mask, '-alpha', 'off', '-compose', 'CopyOpacity', '-composite', '-resize', `${size}x${size}`, to]
		: [from, '-resize', `${size}x${size}`, '-strip', '-quality', '90', to]
	execFileSync('magick', args)
	if (!fs.existsSync(to + '.import')) fs.writeFileSync(to + '.import', settings(file, /_nor_gl|_n\.jpg$/.test(file), !!mask))
	made++
}

for (const asset of fs.readdirSync(root)) {
	const folder = path.join(root, asset)
	if (!fs.statSync(folder).isDirectory()) continue
	if (GROUND[asset]) {
		for (const [kind, end] of [['Diffuse', ''], ['nor_gl', '_n'], ['arm', '_r']])
			put(path.join(folder, `${asset}_${kind}_1k.jpg`), `textures/${GROUND[asset]}${end}.jpg`, 1024)
		continue
	}
	for (const file of fs.readdirSync(path.join(folder, 'textures'))) {
		if (SKIP.test(file)) continue
		const name = file.replace('_1k.jpg', '')
		const mask = LEAVES.includes(asset) && name.endsWith('_diff') ? path.join(folder, 'textures', `${asset}_alpha_1k.jpg`) : null
		put(path.join(folder, 'textures', file), `models/textures/${name}${mask ? '.png' : '.jpg'}`, LARGE.test(name) ? 1024 : 512, mask)
	}
}
console.log(made, 'pictures')
