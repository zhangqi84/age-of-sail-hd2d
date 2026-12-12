# 资源打包设计 §5.3：扩展包、补丁包的签名。签名是整包 SHA-256 的 RSA 签名（PKCS#1 v1.5），
# 放在包旁同名的 .sig 文件。公钥写在这里随基础包发布；私钥只放发布机，不进仓库
# （生成、签名用 tools/export/pack_tool.gd，见 docs/release/build.md）。
class_name PackSignature
extends RefCounted

const SIGNATURE_SUFFIX: String = ".sig"
const CHUNK: int = 1 << 20
## 发布签名公钥（PEM，RSA 4096）。私钥只在发布机，见 docs/release/build.md。
const PUBLIC_KEY: String = """
-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA0eTYlKU9ML42xUVo2VqS
DKGvFnAKmhJbXiaSgPRHsFULocRlPIiWuNQ3nJiKvnkPHcjciPDta9OKvHq7pqCK
zWtnGVw5gAVpYptqZ785q2+pJuKIZ1DrH59S/oGIoiKMv2HT4zaRZsa74r6LfMz+
IXaKQ360GQmOgDJ08kdGQc1Xp9X7/C6uhq9p0A3K3UAeT1GcoUZYhgeeTbHCZPsr
E/UceutVc6Hsj7xh4EO21/98EmPBUOyweSEpoMKjU/pRSmEHUmseMswaqCdHWBuC
PXzq3urGq4+05Fxoe2k8KXSd8kcTIaXVXOSi58KhDkbp1OnSn0mcBFyUi9Nxhurb
PUrbQHfPY0jP5kqcK6IFuRxeB3MKOTbgKxqt424hpdiP/n6B/mvP/jZvjzjVM7hP
hsVPIyJQkJgPjUOi3tWRUx7d2CGzcmNovVqWdSZU+kk8L+TKe4V9lTT81Nus7h4G
tS1tVKLOhtdyXPVdP//V1ERvXw+Dr5uvKMJYZ+xNhp9qS8OKqhipLngwOIWJb9rA
Wa+BRYcPQSpkkOp6MjUx0XYaHWoMTfiFo2D3JkWdyu+JhzdH2//h8B7HWjxdbiGz
Ng0H09qQg7WUwbHITWsRJEkisJojnwwZcovPYJgQN4lw1MnnBY883hdC9BCchkYT
k8UC03AERC1z3jTKI3j6tEMCAwEAAQ==
-----END PUBLIC KEY-----
"""


## 整包 SHA-256，按块读，不把大包整个读进内存。
static func digest(path: String) -> PackedByteArray:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	while file.get_position() < file.get_length():
		context.update(file.get_buffer(CHUNK))
	return context.finish()


static func verify_file(path: String, key_pem: String = PUBLIC_KEY) -> bool:
	var signature_path: String = path + SIGNATURE_SUFFIX
	if key_pem.is_empty() or not FileAccess.file_exists(signature_path):
		return false
	var key: CryptoKey = CryptoKey.new()
	if key.load_from_string(key_pem, true) != OK:
		return false
	var hash: PackedByteArray = digest(path)
	if hash.is_empty():
		return false
	var signature: PackedByteArray = FileAccess.get_file_as_bytes(signature_path)
	return Crypto.new().verify(HashingContext.HASH_SHA256, hash, signature, key)


## 发布机用：给包签名，返回签名字节；失败返回空数组。
static func sign_file(path: String, private_key: CryptoKey) -> PackedByteArray:
	var hash: PackedByteArray = digest(path)
	if hash.is_empty() or private_key == null:
		return PackedByteArray()
	return Crypto.new().sign(HashingContext.HASH_SHA256, hash, private_key)
