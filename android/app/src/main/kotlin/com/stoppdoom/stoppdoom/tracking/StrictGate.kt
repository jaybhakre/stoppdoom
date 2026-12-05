package com.stoppdoom.stoppdoom.tracking

import com.stoppdoom.stoppdoom.data.EnforcementMode
import com.stoppdoom.stoppdoom.data.FeedQuota

// The service separately revalidates the feed, including a recovered visit with no new views.
internal fun needsScrollQuota(quota: FeedQuota): Boolean =
    quota.mode == EnforcementMode.STRICT && quota.stats.watched >= quota.stats.budget
