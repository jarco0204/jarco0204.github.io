// One entry per project. Adding a project is adding an entry here.
// `repo` is optional: leave it out while the code is private. `post` is optional too: the
// slug of a post about the project. An entry with `short` also shows on the home page,
// with that line as its text. `visual` names a drawing in src/components/ProjectVisual.astro.
export type Visual = 'vault-rag' | 'second-brain' | 'compoundr' | 'karp010101' | 'quipu' | 'ubermensch';

export const projects: {
	name: string;
	summary: string;
	status: string;
	repo?: string;
	post?: string;
	short?: string;
	visual?: Visual;
}[] = [
	{
		name: 'vault-rag',
		visual: 'vault-rag',
		short: 'Offline search that finds the right note by meaning, with an evaluation that scores the search.',
		summary:
			'Search over my own notes that runs entirely offline on my laptop. It finds notes by meaning and lists the best matches first. An evaluation with questions I wrote by hand (recall@1, recall@5 and mean reciprocal rank) scores the search. Built with Python, a hand-built index and local models through Ollama.',
		status:
			'Working from the command line. I\'m now testing whether adding keyword search improves the results.',
		post: 'cli-tools-second-brain',
	},
	{
		name: 'Second brain',
		visual: 'second-brain',
		short: 'Over 700 linked notes that started at university, with my own tools to check and quiz them.',
		summary:
			'Over 700 linked notes, from computer science and maths to philosophy, started from my university notes, with my own tools to check its links and quiz me on it. An AI agent helps as librarian.',
		status: 'In use, with practice rounds and a study dashboard just added.',
		post: 'cli-tools-second-brain',
	},
	{
		name: 'compoundr',
		visual: 'compoundr',
		short: 'Can a strategy\'s pick beat simply buying the index? A backtest to find out.',
		summary:
			'A backtest of a simple savings rule: each time a fixed amount is saved, a strategy chooses which broad funds (ETFs) to buy. Does that beat buying the index? Later I\'ll test pretrained time-series models such as Chronos and TimesFM against classic baselines. "The index wins" counts as a valid result. Built with Python, pandas and pytest.',
		status: 'In progress. The backtester and a strict pass/fail test are built; no forecasting model has been tested yet.',
	},
	{
		name: 'karp010101',
		visual: 'karp010101',
		summary:
			'NP-completeness in Go. I\'m building a command-line tool, tests first, to check, solve and reduce between Karp\'s 21 NP-complete problems. An experiment on where random 3-SAT gets hardest will follow.',
		status: 'In progress. The command-line tool verifies SAT solutions. I\'m writing a brute-force solver now; the SAT to 3-SAT reduction comes after.',
	},
	{
		name: 'quipu',
		visual: 'quipu',
		short: 'A budget app that gives me a daily allowance for each pay period.',
		summary:
			'A budget app for one person: a daily allowance for each pay period and the account balances I enter, built to log spending the moment I tap to pay. Private by design: not exposed to the public internet, encrypted connections and nightly backups. Built with Python and SQLite, self-hosted.',
		status: 'Working, in daily use. Purchases I make with Apple Pay on my phone now log themselves.',
	},
	{
		name: 'ubermensch',
		visual: 'ubermensch',
		summary:
			'A private journal service, the groundwork for a council of AI viewpoints that will challenge my decisions. Built with Python and SQLite, with the council planned on LangGraph.',
		status: 'In progress. The journal is in use; the council app isn\'t built yet.',
	},
	{
		name: 'This website',
		summary:
			'The site you\'re reading. Astro on GitHub Pages, deployed by GitHub Actions, with a check before every push that catches secrets and private details.',
		status: 'Live.',
		repo: 'https://github.com/jarco0204/jarco0204.github.io',
	},
];
