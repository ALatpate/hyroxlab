// The calculations of the Blood engine (`Engine/blood`), as C sees them. Written by Tools/luma_engine_header.py.
#pragma once
#include <stddef.h>
#include <stdint.h>

int32_t luma_rmssd(const double *intervals, size_t intervals_count, uint64_t min_beats, double *out, size_t out_count);
int32_t luma_trimp(double minutes, double avg, double rest, double top, int32_t female, double *out, size_t out_count);
double luma_load_from_strain(double s);
double luma_riegel(double d1, double t1, double d2, double k);
double luma_metres(double lat1, double lon1, double lat2, double lon2);
int32_t luma_fastest(const double *t, size_t t_count, const double *d, size_t d_count, double distance, double *out, size_t out_count);
double luma_climb(const double *altitude, size_t altitude_count);
int32_t luma_vo2max(double distance, double seconds, double avg, double rest, double top, double *out, size_t out_count);
int32_t luma_vo2max_resting(double rest, double top, double *out, size_t out_count);
int32_t luma_critical_speed(const double *t, size_t t_count, const double *d, size_t d_count, double most, double *out, size_t out_count);
uint64_t luma_laps(const double *t, size_t t_count, const double *d, size_t d_count, const double *hr, size_t hr_count, double lap, double *out, size_t out_count);
void luma_zone_shares(const double *t, size_t t_count, const double *hr, size_t hr_count, const double *bounds, size_t bounds_count, double *out, size_t out_count);
void luma_zone_seconds(const double *bpm, size_t bpm_count, const double *bounds, size_t bounds_count, double spacing, double *out, size_t out_count);
int32_t luma_decoupling(const double *t, size_t t_count, const double *d, size_t d_count, const double *hr, size_t hr_count, double *out, size_t out_count);
int32_t luma_durability(const double *costs, size_t costs_count, double line, double *out, size_t out_count);
void luma_load_days(const double *loads, size_t loads_count, double fitness0, double fatigue0, double slow, double fast, double *fitness, size_t fitness_count, double *fatigue, size_t fatigue_count, double *form, size_t form_count);
void luma_load_week(const double *loads, size_t loads_count, double *out, size_t out_count);
int32_t luma_polarization(const double *z, size_t z_count, double *out, size_t out_count);
double luma_sleep_need(double base, double strain21, double debt, double nap);
int32_t luma_sleep_score(double asleep, double need, double efficiency, double *out, size_t out_count);
double luma_stress(double pulse, double pulse_mid, double pulse_spread, double hrv, double hrv_mid, double hrv_spread);
double luma_one_rep_max(double kg, double reps);
double luma_resting_energy(double kg, double cm, double age, int32_t male);
double luma_weight_trend(double trend, double kg, double gap, double smoothing);
void luma_energy(double intake, double slope, double low, double high, double kcal_low, double kcal_high, double *out, size_t out_count);
void luma_ring(const double *t, size_t t_count, const double *bpm, size_t bpm_count, double end, double step, double *out, size_t out_count);
void luma_eased(const double *x, size_t x_count, uint64_t reach, int32_t wrap, double *out, size_t out_count);
uint64_t luma_record_stretches(const double *times, size_t times_count, double spacing, double bridge, double *out, size_t out_count);
void luma_record_hours(const double *starts, size_t starts_count, const double *ends, size_t ends_count, double end, double *out, size_t out_count);
uint64_t luma_record_gaps(const double *starts, size_t starts_count, const double *ends, size_t ends_count, double from, double to, double minimum, double *out, size_t out_count);
int32_t luma_cholesky(const double *m, size_t m_count, uint64_t n, double *l, size_t l_count);
int32_t luma_level_near(const double *sleep, size_t sleep_count, const double *strain, size_t strain_count, const double *recovery, size_t recovery_count, double h, double s, double wide, double tall, uint64_t skip, double need, double *out, size_t out_count);
int32_t luma_step(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_cloud(const double *rows, size_t rows_count, const double *point, size_t point_count, double *out, size_t out_count);
int32_t luma_landscape(const double *sleep, size_t sleep_count, const double *strain, size_t strain_count, const double *recovery, size_t recovery_count, double s0, double s1, double t0, double t1, double wide, double tall, uint64_t side, double *out, size_t out_count);
int32_t luma_clock(const double *minutes, size_t minutes_count, const double *bpm, size_t bpm_count, double *out, size_t out_count);
int32_t luma_engine_version(void);
void luma_race_totals(const double *means, size_t means_count, const double *spreads, size_t spreads_count, double day_spread, uint64_t seed, double *totals, size_t totals_count);
uint64_t luma_race_odds(const double *means, size_t means_count, const double *spreads, size_t spreads_count, double day_spread, uint64_t seed, uint64_t races, double *out, size_t out_count, double *bars, size_t bars_count);
double luma_wind(double t, double x);
uint64_t luma_tally(const float *x, size_t x_count, const float *y, size_t y_count, const float *z, size_t z_count, uint64_t from, uint64_t to, double slow, double fast, int32_t footfall, double *out, size_t out_count, double *rates, size_t rates_count);
uint64_t luma_motion_parts(const float *x, size_t x_count, const float *y, size_t y_count, const float *z, size_t z_count, uint64_t from, uint64_t to, double begin, double *out, size_t out_count);
int32_t luma_percentile(const double *x, size_t x_count, double p, double *out, size_t out_count);
int32_t luma_robust_sd(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_sd(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_baseline(const double *history, size_t history_count, uint64_t window, uint64_t minimum, double *out, size_t out_count);
void luma_ewma(const double *x, size_t x_count, double tau, double *out, size_t out_count);
int32_t luma_theil_sen(const double *y, size_t y_count, double *out, size_t out_count);
int32_t luma_mann_kendall(const double *y, size_t y_count, double *out, size_t out_count);
int32_t luma_linear_fit(const double *x, size_t x_count, const double *y, size_t y_count, double *out, size_t out_count);
double luma_student_cdf(double t, double df);
double luma_student_quantile(double p, double df);
int32_t luma_pearson(const double *x, size_t x_count, const double *y, size_t y_count, double *out, size_t out_count);
int32_t luma_spearman(const double *x, size_t x_count, const double *y, size_t y_count, double *out, size_t out_count);
int32_t luma_welch(const double *a, size_t a_count, const double *b, size_t b_count, double *out, size_t out_count);
void luma_benjamini_hochberg(const double *p, size_t p_count, double q, double *keep, size_t keep_count);
int32_t luma_serial(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_invert(const double *m, size_t m_count, uint64_t n, double *inv, size_t inv_count);
int32_t luma_regress(const double *y, size_t y_count, const double *rows, size_t rows_count, uint64_t width, double *out, size_t out_count);
void luma_rolling_mean(const double *x, size_t x_count, uint64_t window, uint64_t least, double *out, size_t out_count);
int32_t luma_plain_median(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_plain_mad(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_variation(const double *x, size_t x_count, double *out, size_t out_count);
int32_t luma_plain_line(const double *x, size_t x_count, const double *y, size_t y_count, double *out, size_t out_count);
uint64_t luma_beats(const double *x, size_t x_count, double fs, double *at, size_t at_count, double *stand, size_t stand_count);
int32_t luma_per_second(const double *count, size_t count_count, const double *at, size_t at_count, const double *runs, size_t runs_count, double *out, size_t out_count);
uint64_t luma_trace_stretches(const double *run, size_t run_count, uint64_t zeros, double *out, size_t out_count);

/// What stopped the last call on this thread, or 0. A call that was stopped answers 0.
uint32_t blood_last_trap_code(void);
