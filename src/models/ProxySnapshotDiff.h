/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#pragma once

#include <QAbstractItemModel>
#include <QVector>

#include "KlashCoreClient.h"

// Moves a list model from its current rows to new ones with the least
// disruptive signal: unchanged structure (same names, same order) only
// emits dataChanged for the rows that differ, so views keep their scroll
// position, selection and hover; anything else is a reset.
template<typename Model>
void applyProxyRows(Model *model, QVector<KlashProxy> &rows, const QVector<KlashProxy> &next)
{
    bool sameStructure = rows.size() == next.size();
    for (int i = 0; sameStructure && i < rows.size(); ++i) {
        sameStructure = rows.at(i).name == next.at(i).name;
    }

    if (!sameStructure) {
        model->beginResetModelPublic();
        rows = next;
        model->endResetModelPublic();
        return;
    }

    for (int i = 0; i < rows.size(); ++i) {
        if (rows.at(i) != next.at(i)) {
            rows[i] = next.at(i);
            const QModelIndex idx = model->index(i, 0);
            Q_EMIT model->dataChanged(idx, idx);
        }
    }
}
