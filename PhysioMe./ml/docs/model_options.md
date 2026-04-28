# Model Options

## V1 recommendation

The recommended v1 temporal classifiers are:

- `GRU`
- `LSTM`

Why:

- simple to train and debug
- good fit for sequence windows from pose data
- easy to export to Core ML
- small enough for iterative PhysioMe fine-tuning

## Future options

Future model families worth evaluating later:

- `ST-GCN`
- `Skeleton Transformer`

Those are not implemented in this scoped pipeline. The current code intentionally stays with recurrent models for the first usable training path.
