#pragma once
#include <stddef.h>
#include <stdint.h>
#define IN const double *
void luma_race_totals(IN means, size_t n, IN spreads, size_t m, double day_spread, uint64_t seed, double *totals, size_t races);
double luma_wind(double t, double x);
int32_t luma_percentile(IN x, size_t n, double p, double *out, size_t m);
int32_t luma_robust_sd(IN x, size_t n, double *out, size_t m);
int32_t luma_sd(IN x, size_t n, double *out, size_t m);
int32_t luma_baseline(IN x, size_t n, uint64_t window, uint64_t minimum, double *out, size_t m);
void luma_ewma(IN x, size_t n, double tau, double *out, size_t m);
int32_t luma_theil_sen(IN y, size_t n, double *out, size_t m);
int32_t luma_mann_kendall(IN y, size_t n, double *out, size_t m);
int32_t luma_linear_fit(IN x, size_t n, IN y, size_t k, double *out, size_t m);
double luma_student_cdf(double t, double df);
double luma_student_quantile(double p, double df);
int32_t luma_pearson(IN x, size_t n, IN y, size_t k, double *out, size_t m);
int32_t luma_spearman(IN x, size_t n, IN y, size_t k, double *out, size_t m);
int32_t luma_welch(IN x, size_t n, IN y, size_t k, double *out, size_t m);
void luma_benjamini_hochberg(IN p, size_t n, double q, double *keep, size_t m);
int32_t luma_serial(IN x, size_t n, double *out, size_t m);
int32_t luma_invert(IN a, size_t c, uint64_t n, double *inv, size_t m);
int32_t luma_regress(IN y, size_t n, IN rows, size_t c, uint64_t width, double *out, size_t m);
int32_t luma_cholesky(IN a, size_t c, uint64_t n, double *l, size_t m);
int32_t luma_level_near(IN sleep, size_t a, IN strain, size_t b, IN recovery, size_t c, double h, double s, double wide, double tall, uint64_t skip, double need, double *out, size_t m);
int32_t luma_step(IN x, size_t n, double *out, size_t m);
int32_t luma_rmssd(IN x, size_t n, uint64_t min_beats, double *out, size_t m);
int32_t luma_trimp(double minutes, double avg, double rest, double top, int32_t female, double *out, size_t m);
double luma_load_from_strain(double s);
double luma_riegel(double d1, double t1, double d2, double k);
double luma_metres(double lat1, double lon1, double lat2, double lon2);
int32_t luma_fastest(IN t, size_t n, IN d, size_t k, double distance, double *out, size_t m);
double luma_climb(IN altitude, size_t n);
uint64_t luma_beats(IN x, size_t n, double fs, double *at, size_t m, double *stand, size_t k);
uint64_t luma_tally(const float *x, size_t a, const float *y, size_t b, const float *z, size_t c, uint64_t from, uint64_t to, double slow, double fast, int32_t footfall, double *out, size_t m, double *rates, size_t k);
