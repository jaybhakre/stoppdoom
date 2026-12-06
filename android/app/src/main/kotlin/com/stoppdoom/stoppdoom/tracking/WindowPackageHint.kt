package com.stoppdoom.stoppdoom.tracking

internal data class WindowPackageHint(val windowId: Int, val packageName: String)

/** Missing/mismatched window metadata requires checking the root's real package. */
internal fun mayReadFeedWindow(windowId: Int, hint: WindowPackageHint?, allowedPackages: Set<String>): Boolean =
    allowedPackages.isNotEmpty() && (hint == null || hint.windowId != windowId || hint.packageName in allowedPackages)
