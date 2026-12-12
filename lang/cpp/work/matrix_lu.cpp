// matrix_lu: a small linear-algebra pipeline on 96x96 f64 matrices. a product
// of two inputs is made symmetric and diagonally dominant, factored by LU with
// partial pivoting, and solved against a right-hand side. every matrix is a
// std::vector allocated for the call

#include "work.hpp"

#include <cmath>
#include <cstdint>
#include <numeric>
#include <utility>
#include <vector>

namespace work::matrix_lu {

namespace {

constexpr int N = 96;

std::vector<double> lu_a, lu_b, lu_rhs;

} // namespace

void init() {
    std::uint64_t s = 0x4C554D4154ULL;
    lu_a.resize(N * N);
    lu_b.resize(N * N);
    for (int i = 0; i < N * N; i++) {
        lu_a[i] = static_cast<double>(bench::rand(s) % 2001) / 1000.0 - 1.0;
        lu_b[i] = static_cast<double>(bench::rand(s) % 2001) / 1000.0 - 1.0;
    }
    lu_rhs.resize(N);
    for (int i = 0; i < N; i++) lu_rhs[i] = static_cast<double>(bench::rand(s) % 1001) / 100.0;
}

double run() {
    const int n = N;
    std::vector<double> m(n * n);
    std::vector<double> s(n * n);
    std::vector<double> x(n);
    std::vector<int> perm(n);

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

    std::iota(perm.begin(), perm.end(), 0);
    for (int k = 0; k < n; k++) {
        int p = k;
        double big = std::abs(s[k * n + k]);
        for (int i = k + 1; i < n; i++) {
            double v = std::abs(s[i * n + k]);
            if (v > big) {
                big = v;
                p = i;
            }
        }
        if (p != k) {
            for (int j = 0; j < n; j++) std::swap(s[k * n + j], s[p * n + j]);
            std::swap(perm[k], perm[p]);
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
    for (int i = 0; i < n; i++) sum += x[i] * static_cast<double>(i + 1);
    return sum;
}

} // namespace work::matrix_lu
