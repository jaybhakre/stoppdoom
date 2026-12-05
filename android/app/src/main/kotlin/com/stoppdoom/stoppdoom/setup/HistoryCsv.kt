package com.stoppdoom.stoppdoom.setup

import com.stoppdoom.stoppdoom.data.HistoryDb
import java.io.Writer

internal fun writeHistoryCsv(db: HistoryDb, writer: Writer) {
    db.runInTransaction {
        db.history().exportRows().use { rows ->
            writeCsvRow(writer, rows.columnNames.asList())
            while (rows.moveToNext()) {
                writeCsvRow(writer, rows.columnNames.indices.map(rows::getString))
            }
        }
    }
}

internal fun writeCsvRow(writer: Writer, columns: List<String?>) {
    columns.forEachIndexed { index, value ->
        if (index > 0) writer.write(",")
        if (value != null) {
            if (value.any { it == ',' || it == '"' || it == '\r' || it == '\n' }) {
                writer.write("\"")
                writer.write(value.replace("\"", "\"\""))
                writer.write("\"")
            } else writer.write(value)
        }
    }
    writer.write("\r\n")
}
