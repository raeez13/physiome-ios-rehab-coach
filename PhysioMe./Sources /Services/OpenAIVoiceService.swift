//
//  OpenAIVoiceService.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 02/12/2025.
//

import Foundation
import AVFoundation

/// Wrapper around OpenAI Text-to-Speech (v1/audio/speech)
/// Uses model gpt-4o-mini-tts and a configurable voice.
final class OpenAIVoiceService: NSObject, AVAudioPlayerDelegate {

    static let shared = OpenAIVoiceService()

    // For local dev: set this in Xcode scheme env vars as OPENAI_API_KEY
    private let apiKey: String = {
        ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? ""
    }()

    /// Change this if you want a different voice later.
    /// Common options in the docs include: "alloy", "verse", "ash", etc.
    private var voiceName: String = "alloy"

    private var player: AVAudioPlayer?
    private var cache: [String: URL] = [:]    // text -> file URL
    private let queue = DispatchQueue(label: "OpenAIVoiceService")

    func speak(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        queue.async {
            if let url = self.cache[trimmed] {
                self.playFile(at: url)
            } else {
                self.generateAndPlay(text: trimmed)
            }
        }
    }

    // MARK: - Private

    private func generateAndPlay(text: String) {
        guard !apiKey.isEmpty else {
            print("⚠️ OpenAI API key not set – no TTS will play.")
            return
        }

        guard let url = URL(string: "https://api.openai.com/v1/audio/speech") else {
            print("Invalid OpenAI TTS URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": "gpt-4o-mini-tts",
            "voice": voiceName,
            "input": text,
            "format": "mp3"
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            print("Failed to encode TTS body: \(error)")
            return
        }

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                print("OpenAI TTS network error: \(error)")
                return
            }

            guard let http = response as? HTTPURLResponse else {
                print("OpenAI TTS: no HTTPURLResponse")
                return
            }

            guard let data = data else {
                print("OpenAI TTS: no data in response")
                return
            }

            // If status is not 2xx, log the error body
            guard (200..<300).contains(http.statusCode) else {
                let bodyText = String(data: data, encoding: .utf8) ?? "<non-UTF8 body>"
                print("OpenAI TTS HTTP \(http.statusCode): \(bodyText)")
                return
            }

            // At this point `data` should be raw audio (mp3)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("mp3")

            do {
                try data.write(to: tempURL)
                self.queue.async {
                    self.cache[text] = tempURL
                    self.playFile(at: tempURL)
                }
            } catch {
                print("Failed to write TTS audio to disk: \(error)")
            }
        }

        task.resume()
    }

    private func playFile(at url: URL) {
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()

            DispatchQueue.main.async {
                self.player?.stop()
                self.player = player
                self.player?.play()
            }
        } catch {
            print("Failed to play TTS audio: \(error)")
        }
    }

    // MARK: - AVAudioPlayerDelegate

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // Optional hook
    }
}
