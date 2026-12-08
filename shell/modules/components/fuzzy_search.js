.pragma library

function fuzzyMatch(query, target) {
    if (!query || query.length === 0)
        return true;
    if (!target || target.length === 0)
        return false;
    const q = String(query).toLowerCase();
    const t = String(target).toLowerCase();
    let qi = 0;
    for (let i = 0; i < t.length && qi < q.length; i++) {
        if (t[i] === q[qi])
            qi++;
    }
    return qi === q.length;
}

function fuzzyScore(query, target) {
    if (!query || query.length === 0)
        return 0;
    if (!target || target.length === 0)
        return -1;
    const q = String(query).toLowerCase();
    const t = String(target).toLowerCase();

    if (t.includes(q))
        return 1000 + (100 - t.length);

    let qi = 0;
    let score = 0;
    let consecutive = 0;
    let maxConsecutive = 0;
    for (let i = 0; i < t.length && qi < q.length; i++) {
        if (t[i] === q[qi]) {
            qi++;
            consecutive++;
            if (consecutive > maxConsecutive)
                maxConsecutive = consecutive;
            if (i === 0 || " -_".includes(t[i - 1]))
                score += 10;
        } else {
            consecutive = 0;
        }
    }
    return qi === q.length ? score + maxConsecutive * 5 : -1;
}
