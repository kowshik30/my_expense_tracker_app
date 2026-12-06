package com.selavu.device

import com.google.mlkit.vision.text.Text
import kotlin.math.abs
import kotlin.math.max

/** Preserve receipt rows when ML Kit splits labels and prices into columns. */
object ReceiptOcr {
    fun orderedText(text: Text): String {
        val lines = text.textBlocks.flatMap { it.lines }
        if (lines.any { it.boundingBox == null }) return text.text
        val rows = mutableListOf<MutableList<Text.Line>>()
        for (line in lines.sortedBy { it.boundingBox!!.centerY() }) {
            val bounds = line.boundingBox!!
            val row = rows.lastOrNull()
            val reference = row?.firstOrNull()?.boundingBox
            if (row != null && reference != null && abs(bounds.centerY() - reference.centerY()) <= max(bounds.height(), reference.height()) * 0.6) {
                row.add(line)
            } else {
                rows.add(mutableListOf(line))
            }
        }
        return rows.joinToString("\n") { row -> row.sortedBy { it.boundingBox!!.left }.joinToString(" ") { it.text } }
    }
}
