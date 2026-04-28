"""Compact LSTM classifier for temporal movement-quality classification."""

from __future__ import annotations

import torch
from torch import nn


class LSTMSequenceClassifier(nn.Module):
    """A small bidirectional LSTM classifier for pose feature sequences."""

    def __init__(
        self,
        input_size: int,
        hidden_size: int = 128,
        num_layers: int = 2,
        num_classes: int = 3,
        dropout: float = 0.2,
        bidirectional: bool = True,
    ) -> None:
        super().__init__()
        self.encoder = nn.LSTM(
            input_size=input_size,
            hidden_size=hidden_size,
            num_layers=num_layers,
            batch_first=True,
            dropout=dropout if num_layers > 1 else 0.0,
            bidirectional=bidirectional,
        )
        projection_size = hidden_size * (2 if bidirectional else 1)
        self.head = nn.Sequential(
            nn.LayerNorm(projection_size),
            nn.Dropout(dropout),
            nn.Linear(projection_size, projection_size // 2),
            nn.ReLU(),
            nn.Dropout(dropout),
            nn.Linear(projection_size // 2, num_classes),
        )
        self.bidirectional = bidirectional

    def forward(self, inputs: torch.Tensor, lengths: torch.Tensor | None = None) -> torch.Tensor:
        if lengths is not None:
            packed = nn.utils.rnn.pack_padded_sequence(
                inputs,
                lengths.cpu(),
                batch_first=True,
                enforce_sorted=False,
            )
            _, (hidden, _) = self.encoder(packed)
        else:
            _, (hidden, _) = self.encoder(inputs)
        if self.bidirectional:
            final_hidden = torch.cat([hidden[-2], hidden[-1]], dim=-1)
        else:
            final_hidden = hidden[-1]
        return self.head(final_hidden)
