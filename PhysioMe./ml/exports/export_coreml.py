"""Export a trained GRU/LSTM checkpoint to Core ML."""

from __future__ import annotations

import argparse
from pathlib import Path

from ..training.train import choose_device, load_checkpoint, require_torch, restore_model_from_checkpoint
from ..utils.io_helpers import write_text



def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkpoint", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("ml/exports/StruggleClassifier_UI_PRMD_Base.mlpackage"))
    parser.add_argument("--io-doc", type=Path, default=Path("ml/exports/model_io_contract.md"))
    return parser



def export_checkpoint_to_coreml(checkpoint_path: Path, output_path: Path, io_doc_path: Path) -> None:
    require_torch()
    try:
        import coremltools as ct
        import torch
    except ModuleNotFoundError:
        raise SystemExit("coremltools is not installed. Install coremltools before exporting Core ML packages.")

    checkpoint = load_checkpoint(checkpoint_path, map_location="cpu")
    device = choose_device("cpu")
    model = restore_model_from_checkpoint(checkpoint, device)
    model.eval()

    sequence_length = int(checkpoint["sequence_length"])
    input_size = int(checkpoint["input_size"])

    # The exported model contract is the temporal training contract: one pose_sequence
    # tensor. The current iOS wrapper still has a lightweight summary-feature path, so
    # deployment requires keeping this contract document and Swift preprocessing aligned.
    class ExportWrapper(torch.nn.Module):
        def __init__(self, base_model):
            super().__init__()
            self.base_model = base_model

        def forward(self, pose_sequence):
            logits = self.base_model(pose_sequence, None)
            return torch.softmax(logits, dim=-1)

    example_input = torch.zeros((1, sequence_length, input_size), dtype=torch.float32)
    wrapper = ExportWrapper(model)
    wrapper.eval()
    with torch.no_grad():
        traced = torch.jit.trace(wrapper, example_input)
    classifier_config = ct.ClassifierConfig(
        class_labels=["OK", "STRUGGLE", "UNSAFE"],
        predicted_feature_name="classLabel",
        predicted_probabilities_output="classProbability",
    )
    coreml_model = ct.convert(
        traced,
        convert_to="mlprogram",
        inputs=[ct.TensorType(name="pose_sequence", shape=example_input.shape)],
        outputs=[ct.TensorType(name="classProbability")],
        classifier_config=classifier_config,
    )
    coreml_model.author = "PhysioMe"
    coreml_model.version = "1.0"
    coreml_model.short_description = "Temporal pose classifier for movement struggle and unsafe pattern detection"
    coreml_model.user_defined_metadata["feature_names"] = ",".join(checkpoint.get("feature_names", []))
    coreml_model.user_defined_metadata["label_order"] = "OK,STRUGGLE,UNSAFE"

    output_path.parent.mkdir(parents=True, exist_ok=True)
    coreml_model.save(str(output_path))
    _write_io_contract(checkpoint, output_path, io_doc_path)



def _write_io_contract(checkpoint: dict, output_path: Path, io_doc_path: Path) -> None:
    content = f"""# Model IO Contract

Export package: `{output_path}`

- Input name: `pose_sequence`
- Input tensor shape: `[1, {checkpoint['sequence_length']}, {checkpoint['input_size']}]`
- Feature ordering: `{', '.join(checkpoint.get('feature_names', []))}`
- Label ordering: `OK`, `STRUGGLE`, `UNSAFE`
- Predicted label output: `classLabel`
- Predicted probabilities output: `classProbability`
- Preprocessing notes: use the exact prepared temporal features produced by `ml/utils/feature_extraction.py` and the feature order saved in the checkpoint.
- Exercise-family assumptions: v1 assumes one of `shoulder_rotation`, `arm_raise`, `shoulder_extension`, `deep_squat`, `side_lunge`, or `active_straight_leg_raise`.
"""
    write_text(io_doc_path, content)



def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    export_checkpoint_to_coreml(args.checkpoint, args.output, args.io_doc)
    print(f"exported Core ML package to {args.output}")
    print(f"model IO contract written to {args.io_doc}")


if __name__ == "__main__":
    main()
