/* file_state.c -- task-local fd table for the stdio file hooks. */
#include "gosfile.h"

struct gos_file_slot gos_file_slots[GOS_FILE_SLOTS];
