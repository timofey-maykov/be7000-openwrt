def percent(done, total):
    if not total:
        return 0
    return 100 * done // total
