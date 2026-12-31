/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at https://mozilla.org/MPL/2.0/. */

#include <stddef.h>
#include <hb.h>

#define LAYOUT(type, field) sizeof(type), __alignof(type), offsetof(type, field)

static const unsigned values[] = {
  HB_VERSION_MAJOR, HB_VERSION_MINOR, HB_VERSION_MICRO,
  HB_MEMORY_MODE_DUPLICATE, sizeof(hb_bool_t), sizeof(hb_face_t *),
  LAYOUT(hb_feature_t, end),
  LAYOUT(hb_glyph_info_t, cluster), offsetof(hb_glyph_info_t, var2),
  LAYOUT(hb_glyph_position_t, x_offset), offsetof(hb_glyph_position_t, var),
  LAYOUT(hb_draw_state_t, current_y), offsetof(hb_draw_state_t, reserved1),
  LAYOUT(hb_variation_t, value), LAYOUT(hb_font_extents_t, line_gap),
  offsetof(hb_font_extents_t, reserved1),
  HB_DIRECTION_LTR, HB_DIRECTION_RTL, HB_DIRECTION_TTB, HB_DIRECTION_BTT,
  HB_GLYPH_FLAG_UNSAFE_TO_BREAK, sizeof(hb_language_t)
};

__declspec(dllexport) unsigned gp_hb_abi_count(void)
{
  return sizeof(values) / sizeof(values[0]);
}

__declspec(dllexport) unsigned gp_hb_abi_value(unsigned index)
{
  return index < gp_hb_abi_count() ? values[index] : 0;
}

__declspec(dllexport) void gp_hb_abi_callback(hb_draw_cubic_to_func_t callback,
                                             void *data)
{
  hb_draw_state_t state = HB_DRAW_STATE_DEFAULT;
  state.path_open = 1;
  state.current_y = -1.25f;
  callback(NULL, data, &state, 2.5f, -3.5f, 4.5f, 5.5f, -6.5f, 7.5f, data);
}
