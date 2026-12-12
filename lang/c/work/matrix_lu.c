// matrix_lu: a small linear-algebra pipeline on 96x96 f64 matrices. a product
// of two inputs is made symmetric and diagonally dominant, factored by LU with
// partial pivoting, and solved against a right-hand side. every matrix is
// allocated for the call

#include "work.h"

#include <math.h>

#define LU_N 96

static double lu_a[LU_N * LU_N];
static double lu_b[LU_N * LU_N];
static double lu_rhs[LU_N];

void w_matrix_lu_init(void) {
    uint64_t s = 0x4C554D4154ULL;
    for (int i = 0; i < LU_N * LU_N; i++) {
        lu_a[i] = (double)(bench_rand(&s) % 2001) / 1000.0 - 1.0;
        lu_b[i] = (double)(bench_rand(&s) % 2001) / 1000.0 - 1.0;
    }
    for (int i = 0; i < LU_N; i++) lu_rhs[i] = (double)(bench_rand(&s) % 1001) / 100.0;
}

double w_matrix_lu(void) {
    const int n = LU_N;
    double *m = calloc((size_t)n * n, sizeof *m);
    double *s = malloc((size_t)n * n * sizeof *s);
    double *x = malloc((size_t)n * sizeof *x);
    int *perm = malloc((size_t)n * sizeof *perm);
    if (m == NULL || s == NULL || x == NULL || perm == NULL) {
        free(m);
        free(s);
        free(x);
        free(perm);
        return -1.0;
    }

    for (int i = 0; i < n; i++) {
        for (int k = 0; k < n; k++) {
            double aik = lu_a[i * n + k];
            for (int j = 0; j < n; j++) m[i * n + j] += aik * lu_b[k * n + j];
        }
    }
    for (int i = 0; i < n; i++) {
        for (int j = 0; j < n; j++) s[i * n + j] = m[i * n + j] + m[j * n + i];
        s[i * n + i] += 4.0 * n;
    }

    for (int i = 0; i < n; i++) perm[i] = i;
    for (int k = 0; k < n; k++) {
        int p = k;
        double big = fabs(s[k * n + k]);
        for (int i = k + 1; i < n; i++) {
            double v = fabs(s[i * n + k]);
            if (v > big) {
                big = v;
                p = i;
            }
        }
        if (p != k) {
            for (int j = 0; j < n; j++) {
                double t = s[k * n + j];
                s[k * n + j] = s[p * n + j];
                s[p * n + j] = t;
            }
            int t = perm[k];
            perm[k] = perm[p];
            perm[p] = t;
        }
        for (int i = k + 1; i < n; i++) {
            double f = s[i * n + k] / s[k * n + k];
            s[i * n + k] = f;
            for (int j = k + 1; j < n; j++) s[i * n + j] -= f * s[k * n + j];
        }
    }

    for (int i = 0; i < n; i++) {
        double v = lu_rhs[perm[i]];
        for (int j = 0; j < i; j++) v -= s[i * n + j] * x[j];
        x[i] = v;
    }
    for (int i = n - 1; i >= 0; i--) {
        double v = x[i];
        for (int j = i + 1; j < n; j++) v -= s[i * n + j] * x[j];
        x[i] = v / s[i * n + i];
    }

    double sum = 0;
    for (int i = 0; i < n; i++) sum += x[i] * (double)(i + 1);
    free(m);
    free(s);
    free(x);
    free(perm);
    return sum;
}
