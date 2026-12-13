/* Sarkwo level solver: breadth-first search backwards from the goal state.
 * A move takes one ball along the track to any point it can reach without
 * passing another ball. Moves are reversible, so the distance of a state
 * from the goal is the minimal number of moves needed to solve it.
 * stdin:  P k ; per point: degree neighbours... ; k goal points ;
 *         wanted distance ; seed
 * stdout: maximal distance, chosen distance, k start points
 * Copyright 2026 Johannes Möller, Syhra - Apache License 2.0 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int P, K, adj[64][4], deg[64], goal[5];
static unsigned char *dist;
static unsigned *queue;

static unsigned enc(const int *p) {
    unsigned s = 0;
    for (int i = K - 1; i >= 0; i--) s = s * P + p[i];
    return s;
}
static void dec(unsigned s, int *p) {
    for (int i = 0; i < K; i++) { p[i] = s % P; s /= P; }
}

int main(void) {
    int want, seed;
    if (scanf("%d %d", &P, &K) != 2) return 1;
    for (int i = 0; i < P; i++) {
        scanf("%d", &deg[i]);
        for (int j = 0; j < deg[i]; j++) scanf("%d", &adj[i][j]);
    }
    for (int i = 0; i < K; i++) scanf("%d", &goal[i]);
    scanf("%d %d", &want, &seed);
    srand(seed);
    unsigned n = 1;
    for (int i = 0; i < K; i++) n *= P;
    dist = malloc(n);
    queue = malloc(sizeof(unsigned) * n);
    memset(dist, 255, n);
    unsigned qh = 0, qt = 0, g = enc(goal);
    dist[g] = 0; queue[qt++] = g;
    int maxd = 0;
    while (qh < qt) {
        unsigned s = queue[qh++];
        int p[5], occ[64] = {0};
        dec(s, p);
        for (int i = 0; i < K; i++) occ[p[i]] = 1;
        for (int b = 0; b < K; b++) {
            int seen[64] = {0}, st[64], sp = 0, home = p[b];
            seen[home] = 1; st[sp++] = home;
            while (sp) {
                int v = st[--sp];
                for (int j = 0; j < deg[v]; j++) {
                    int w = adj[v][j];
                    if (seen[w] || occ[w]) continue;
                    seen[w] = 1; st[sp++] = w;
                    p[b] = w;
                    unsigned t = enc(p);
                    if (dist[t] == 255) {
                        dist[t] = dist[s] + 1;
                        if (dist[t] > maxd) maxd = dist[t];
                        queue[qt++] = t;
                    }
                }
            }
            p[b] = home;
        }
    }
    int d = want < maxd ? want : maxd;
    /* among the states at distance d prefer those without a ball on its own
       target; pick one at random (reservoir sampling) */
    unsigned pick = g; long cnt = 0; int bestscore = -1;
    for (unsigned i = 0; i < qt; i++) {
        unsigned s = queue[i];
        if (dist[s] != d) continue;
        int p[5], score = 0;
        dec(s, p);
        for (int b = 0; b < K; b++) if (p[b] != goal[b]) score++;
        if (score > bestscore) { bestscore = score; cnt = 0; }
        if (score == bestscore && rand() % (++cnt) == 0) pick = s;
    }
    int p[5];
    dec(pick, p);
    printf("%d %d", maxd, d);
    for (int i = 0; i < K; i++) printf(" %d", p[i]);
    printf("\n");
    return 0;
}
