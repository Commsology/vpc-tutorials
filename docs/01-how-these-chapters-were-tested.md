# How the chapters of this IBM Cloud VPC series were tested
<!-- evidence: none -->
<!-- style: v1 -->

Learn what each chapter's statements rest on, how the test record is kept for every chapter, and what a chapter without steps cites instead of running.

This is the second introductory chapter of the series on building a hub-and-spoke IBM Cloud VPC estate. The series is useful only if its statements are true. This chapter says how that is made so, and where the proof is kept.

![A chapter run in the lab and IBM pages read and linked both feed the evidence file, and the chapter page carries a marker that says executed, cited or blocked.](images/01/how-a-chapter-is-proved.drawio.svg)

[Download the diagram](images/01/how-a-chapter-is-proved.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows where the proof for a chapter comes from.

1. Steps run in the lab account make a chapter executed.
2. IBM pages that were read and linked make a chapter cited.
3. The evidence file has the same name as the chapter. It holds the decisions, what a tester checks, each IBM page and the gaps.
4. The chapter page carries a marker: executed, cited or blocked.

## Terms used in this tutorial

- **Executed**: the steps of a chapter were run in the lab account.
- **Cited**: the chapter rests on IBM pages that were read and linked, and nothing was run.
- **Blocked**: the steps could not be run, and the test record says why.
- **Evidence file**: the test record of one chapter. It has the same name as the chapter.
- **Lab**: the IBM Cloud account and resource group the chapters are run in.

## The rule

Every statement in a chapter is one of two things:

1. **A result that was run in the lab.** The steps were executed, and the output was read.
2. **A fact from an IBM page**, with the link in the chapter. The page was read.

A statement that is neither is left out. If a chapter needs a statement that nobody has tested or cited, the gap is written in the test record and the chapter does not say it.

## How a chapter is made

The method has three steps, and it repeats:

1. **Write** the chapter from IBM's documentation and the CLI's own help.
2. **Run** it as a reader would, in the lab, from the chapter's starting point, by a tester who did not write the draft.
3. **Correct** the chapter to match what happened, and record what was learned.

A chapter that runs and then changes is run again. A chapter is done when a run of the whole chapter from its starting point, by a tester who did not write it, is clean.

## Where the proof is kept

Each chapter has an evidence file. It holds:

- the decisions made while writing, and why;
- what a tester checks;
- every IBM page used, the date it was read, and the sentence that supports each statement;
- the gaps: what the chapter says that no source backs.

The evidence files are in the folder `evidence/` of the source files of this series, and are not published with the chapters. Each chapter's source carries a marker that says whether it was executed, cited, blocked or has no result yet.

## What the series does with IBM's own pages

- Where IBM's pages and the CLI help disagree, the chapters follow the CLI help and say what the page gets wrong. Chapter 22 warns about wrong option names. Chapter 57 lists IBM's DNS sharing examples that use the wrong command.
- Where IBM's pages disagree with each other, the chapter says so and links both.
- A chapter uses the setting IBM's current page names as its main path. Any other setting is a labelled alternative.
- A negative result is a result. "IBM's page does not say this" is recorded.

## What a chapter without steps does

Chapters that compare options have no steps. Chapters 17, 28, 40, 49, 57, 75, 76, 79 and 83 are examples. They cite IBM's pages and say what each option is, what each costs where IBM gives a price, and which pages describe a retired offering.

## The lab account

The lab account is shared with other teams. The chapters touch only resources in the resource group `vpct-lab` or tagged `project:vpc-tutorials`. Each chapter lists the existing service authorizations first, because another team's authorization can make a rule of yours look as if it works.

## Next steps

Chapter 2 maps vSphere and NSX terms to VPC terms. Chapter 10 starts the build.

## Where these come from

- `WRITING.md` and `research/2026-10-28-build-plan.md` in the source files of this series: the evidence rules and the method.
