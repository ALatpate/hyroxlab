#pragma once
#include <stddef.h>
#include <stdint.h>
void luma_race_totals(const double *means, size_t n, const double *spreads, size_t m, double day_spread, uint64_t seed, double *totals, size_t races);
double luma_wind(double t, double x);
