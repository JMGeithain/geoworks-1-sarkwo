/* Sarkwo level solver for the push rules (see tools/rules.py).
 * Every state (positions of the k balls on the P track points) gets its four
 * successors (one push each); a backward breadth-first search from the goal
 * then gives the minimal number of pushes for every solvable state.
 * stdin:  W H ; W*H link bytes ; k ; k goal points (grid index) ;
 *         wanted distance ; seed
 * stdout: maximal distance, chosen distance, k start points (grid index),
 *         number of solvable states
 * Copyright 2026 Johannes Möller, Syhra - Apache License 2.0 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAXN 130
static int W, H, N, P, K, links[MAXN], pt[MAXN], ix[MAXN], goal[5];
static const int BIT[4] = {1, 2, 4, 8};

static int delta(int d) { return d == 0 ? 1 : d == 1 ? -W : d == 2 ? -1 : W; }
static int popc(int v) { int c = 0; while (v) { c += v & 1; v >>= 1; } return c; }

/* one push: pos[] grid indices, changed in place */
static void push(int *pos, int D) {
    int head[5], moving[5], want[5], wdir[5];
    static unsigned char seen[5][MAXN];
    for (int i = 0; i < K; i++) {
        head[i] = D;
        moving[i] = (links[pos[i]] & BIT[D]) != 0;
        memset(seen[i], 0, N);
        seen[i][pos[i]] = 1;
    }
    for (;;) {
        for (int i = 0; i < K; i++) {
            if (!moving[i]) continue;
            int p = pos[i], h = head[i], back = h ^ 2, ch = -1;
            if (D != back && (links[p] & BIT[D])) ch = D;
            else if (h != back && (links[p] & BIT[h])) ch = h;
            else if (popc(links[p]) == 2)
                for (int c = 0; c < 4; c++)
                    if (c != back && (links[p] & BIT[c])) ch = c;
            if (ch < 0) { moving[i] = 0; continue; }
            int q = p + delta(ch);
            if (seen[i][q]) { moving[i] = 0; continue; }
            want[i] = q; wdir[i] = ch;
        }
        int changed = 1;
        while (changed) {
            changed = 0;
            for (int i = 0; i < K; i++) {
                if (!moving[i]) continue;
                int q = want[i], bl = 0;
                for (int j = 0; j < K; j++)
                    if (j != i && pos[j] == q && (!moving[j] || want[j] == pos[i])) bl = 1;
                for (int k = 0; k < i; k++)
                    if (moving[k] && want[k] == q) bl = 1;
                if (bl) { moving[i] = 0; changed = 1; }
            }
        }
        int any = 0;
        for (int i = 0; i < K; i++)
            if (moving[i]) {
                any = 1; pos[i] = want[i]; head[i] = wdir[i]; seen[i][want[i]] = 1;
            }
        if (!any) return;
    }
}

static long enc(const int *pos) {   /* -1 if two balls share a point */
    long s = 0;
    for (int i = K - 1; i >= 0; i--) {
        for (int j = 0; j < i; j++) if (pos[j] == pos[i]) return -1;
        s = s * P + ix[pos[i]];
    }
    return s;
}
static void dec(long s, int *pos) {
    for (int i = 0; i < K; i++) { pos[i] = pt[s % P]; s /= P; }
}

int main(void) {
    int want, seed;
    if (scanf("%d %d", &W, &H) != 2) return 1;
    N = W * H;
    for (int i = 0; i < N; i++) {
        scanf("%d", &links[i]);
        if (links[i]) { ix[i] = P; pt[P++] = i; }
    }
    scanf("%d", &K);
    for (int i = 0; i < K; i++) scanf("%d", &goal[i]);
    scanf("%d %d", &want, &seed);
    srand(seed);
    long S = 1;
    for (int i = 0; i < K; i++) S *= P;
    int *succ = malloc(sizeof(int) * S * 4);
    int *cnt = calloc(S + 1, sizeof(int));
    for (long s = 0; s < S; s++) {
        int pos[5];
        dec(s, pos);
        if (enc(pos) < 0) { for (int d = 0; d < 4; d++) succ[s * 4 + d] = -1; continue; }
        for (int d = 0; d < 4; d++) {
            int q[5];
            memcpy(q, pos, sizeof q);
            push(q, d);
            long t = enc(q);
            succ[s * 4 + d] = t == s ? -1 : (int)t;
            if (t != s) cnt[t]++;
        }
    }
    /* reverse edges */
    int *start = malloc(sizeof(int) * (S + 1)), *rev = malloc(sizeof(int) * S * 4);
    start[0] = 0;
    for (long s = 0; s < S; s++) start[s + 1] = start[s] + cnt[s];
    memset(cnt, 0, sizeof(int) * (S + 1));
    for (long s = 0; s < S; s++)
        for (int d = 0; d < 4; d++) {
            int t = succ[s * 4 + d];
            if (t >= 0) rev[start[t] + cnt[t]++] = (int)s;
        }
    unsigned char *dist = malloc(S);
    memset(dist, 255, S);
    int *queue = malloc(sizeof(int) * S);
    long qh = 0, qt = 0, g = enc(goal);
    dist[g] = 0; queue[qt++] = (int)g;
    int maxd = 0;
    while (qh < qt) {
        int s = queue[qh++];
        for (int e = start[s]; e < start[s + 1]; e++) {
            int t = rev[e];
            if (dist[t] == 255) {
                dist[t] = dist[s] + 1;
                if (dist[t] > maxd) maxd = dist[t];
                queue[qt++] = t;
            }
        }
    }
    int d = want < maxd ? want : maxd;
    long pick = g, n = 0; int best = -1;
    for (long i = 0; i < qt; i++) {
        int s = queue[i], pos[5], score = 0;
        if (dist[s] != d) continue;
        dec(s, pos);
        for (int b = 0; b < K; b++) if (pos[b] != goal[b]) score++;
        if (score > best) { best = score; n = 0; }
        if (score == best && rand() % (++n) == 0) pick = s;
    }
    int pos[5];
    dec(pick, pos);
    printf("%d %d", maxd, d);
    for (int i = 0; i < K; i++) printf(" %d", pos[i]);
    printf(" %ld\n", qt);
    return 0;
}
