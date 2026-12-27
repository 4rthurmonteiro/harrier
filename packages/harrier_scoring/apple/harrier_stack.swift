// Reads which technologies a job posting asks for, with Apple's on-device model.
//
// harrier_scoring runs this program because the model only has a Swift API.
// It gets one JSON object per line, {"id", "title", "description"}, and answers
// each with {"id", "stack"} or {"id", "error"}. Everything else is done in Dart.
//
// Exits with 2 when the model is not available on this Mac.
// To build it, see docs/SCORING.md.

import Foundation
import FoundationModels

struct Posting: Decodable {
  let id: String
  let title: String
  let description: String
}

struct Answer: Encodable {
  let id: String
  var stack: [String]?
  var error: String?
}

@Generable
struct Facts {
  @Guide(
    description: "Programming languages and frameworks the job requires, most important first", .maximumCount(5))
  var stack: [String]
}

let instructions = """
  You extract facts from job postings. Use only what the posting says.
  When a posting lists several roles, cover the languages and frameworks of all of them.
  """

/// Characters of the description sent, tried in order. The model holds 4,096
/// tokens, and some languages use more tokens per character than others.
let limits = [6000, 3000, 1200]

/// Seconds to wait before trying again when the system limits background use.
let waits: [UInt64] = [5, 15, 30]

func readStack(_ posting: Posting) async throws -> [String] {
  var limit = 0
  var wait = 0
  while true {
    let prompt = "Title: \(posting.title)\nDescription: \(posting.description.prefix(limits[limit]))"
    do {
      let session = LanguageModelSession(instructions: instructions)
      let options = GenerationOptions(sampling: .greedy)
      return try await session.respond(to: prompt, generating: Facts.self, options: options).content.stack
    } catch LanguageModelSession.GenerationError.exceededContextWindowSize where limit + 1 < limits.count {
      limit += 1
    } catch LanguageModelSession.GenerationError.rateLimited where wait < waits.count {
      try await Task.sleep(nanoseconds: waits[wait] * 1_000_000_000)
      wait += 1
    }
  }
}

@main
struct HarrierStack {
  static func main() async {
    if case .unavailable(let reason) = SystemLanguageModel.default.availability {
      FileHandle.standardError.write(Data("Apple's on-device model is not available: \(reason)\n".utf8))
      exit(2)
    }
    while let line = readLine() {
      guard let posting = try? JSONDecoder().decode(Posting.self, from: Data(line.utf8)) else {
        FileHandle.standardError.write(Data("Not a posting: \(line.prefix(200))\n".utf8))
        exit(1)
      }
      var answer = Answer(id: posting.id)
      do {
        answer.stack = try await readStack(posting)
      } catch {
        answer.error = error.localizedDescription
      }
      let data = try! JSONEncoder().encode(answer)
      FileHandle.standardOutput.write(data + Data("\n".utf8))
    }
  }
}
