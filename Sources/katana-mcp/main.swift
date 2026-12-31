import Foundation
import KatanaAgent

//the agents start this one and talk to it through the standard input and output, one message per line.
//It doesn't touch the amp, it only passes the requests to the app that's open.
let server = MCPServer { try AgentSocket.ask($0) }

//the output is only for messages, and each one has to go out right away.
setvbuf(stdout, nil, _IOLBF, 0)

while let line = readLine() {
    if let answer = server.answer(line) { print(answer) }
}
