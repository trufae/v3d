module font

import encoding.binary

fn test_short_loca_expands_offsets_above_64k() {
	mut bytes := []u8{len: 106}
	binary.big_endian_put_u16_at(mut bytes, 2, 4)
	copy(mut bytes[12..16], 'head'.bytes())
	binary.big_endian_put_u32_at(mut bytes, 44, 20)
	copy(mut bytes[28..32], 'loca'.bytes())
	binary.big_endian_put_u32_at(mut bytes, 100, 36)
	binary.big_endian_put_u32_at(mut bytes, 6, 40)
	binary.big_endian_put_u16_at(mut bytes, 100, 102)
	binary.big_endian_put_u16_at(mut bytes, 43000, 104)
	expand_offsets(mut bytes)!
	assert binary.big_endian_u16_at(bytes, 94) == 1
	assert binary.big_endian_u32_at(bytes, 32) == 86200
	assert binary.big_endian_u32_at(bytes, 36) == 106
	assert binary.big_endian_u32_at(bytes, 40) == 12
	assert binary.big_endian_u32_at(bytes, 114) == 86000
}
