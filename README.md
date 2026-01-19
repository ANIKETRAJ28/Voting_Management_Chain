# Project Setup

- Install dependencies:
  ```bash
  forge install
  ```
- Compile the project:
  ```bash
  forge build
  ```
- Start a local Ethereum node:
  ```bash
  anvil
  ```
- Deploy the contracts:
  ```bash
  forge create --rpc-url http://localhost:8545 --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 .\src\VotingManager.sol:VotingManager --broadcast
  ```
