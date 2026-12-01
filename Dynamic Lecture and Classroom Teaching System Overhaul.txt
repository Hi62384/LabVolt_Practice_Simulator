# Complete Dynamic Lecture and Classroom Teaching System Overhaul

## 1. Overall objective

Completely overhaul the lecture system in LabVolt / Program Simulator.

The current lecture system is too repetitive, predictable, educationally ineffective, and dependent on predetermined presentation slides, narration intervals, and lecture durations.

Replace it with a highly dynamic, randomized, personality-driven teaching system in which every lecture feels like an actual teacher teaching a class rather than a prerecorded presentation.

The new system must be built around three fundamental components:

- **Segments:** Individual curriculum topics that must be taught.
- **Minisegments:** Randomly selected teaching actions performed within a segment.
- **Class events:** Randomly selected activities that can occur between segments.

Maximize randomness, variety, educational quality, immersion, performance, and AI efficiency.

Anything that can reasonably be generated, designed, configured, or calculated once and permanently included in the project must be implemented that way rather than repeatedly consuming AI requests.

## 2. Scope

This overhaul should focus specifically on:

- Curriculum generation.
- Lecture progression.
- Educational content quality.
- Segments.
- Randomized minisegments.
- Randomized class events.
- Teacher-specific teaching behavior.
- Physical whiteboard writing, drawing, and erasing.
- Static educational presentations.
- Continuous lecture narration.
- Integration with existing student conversations and interruptions.
- AI-generated end-of-lecture assessments.
- Classroom user experience.
- Performance and AI usage optimization.
- Multiplayer synchronization.

Do not perform a comprehensive overhaul of advanced NPC environmental awareness, general-purpose world interactions, intelligent laboratory assistance, or procedural animations during this task.

Preserve those existing systems and provide suitable integration points for future improvements.

Do not unnecessarily modify the existing character dossiers, persistent memories, voices, microphone system, or NPC population architecture.

## 3. Inspect the existing implementation

Deeply inspect the latest repository state before making changes.

The previous repository inspection identified several important files, including:

- `scripts/campus/academics/adaptive_lesson.gd`
- `scripts/campus/academics/class_lesson_plan.gd`
- `scripts/campus/academics/lecture_director.gd`
- `scripts/campus/academics/lesson_board_state.gd`
- `scripts/campus/academics/faculty.gd`
- `scripts/campus/academics/class_start/room_classes.gd`
- `scripts/campus/academics/classroom_events/event_selector.gd`
- `scripts/campus/academics/classroom_events/service.gd`
- `scripts/campus/academics/classroom_students.gd`
- `scripts/campus/academics/ai_assessment_plan.gd`
- `scripts/campus/academics/teaching_board.gd`
- `scripts/campus/academics/classroom_visuals.gd`
- `scripts/campus/academics/teacher_speech_player.gd`
- `scripts/campus/courses/course_provider.gd`
- `scripts/school_session.gd`

Previously confirmed problems include:

- Six predetermined teaching stages.
- Fixed percentage-based stage durations.
- Lecture progression based on elapsed time.
- Presentation content selected according to timestamps.
- Narration selected using fixed time slots.
- Teachers remaining silent after exhausting the current stage's narration.
- Curriculum content consisting of large blocks of technical information rather than carefully structured explanations.
- Classroom activities being constrained by the remaining lecture duration.
- Assessment generation primarily consisting of AI-selected focus categories and randomization seeds rather than actual AI-authored questions.
- Separate classroom lifecycle implementations that need to behave consistently.

Reinspect these findings against the current repository.

Reuse existing reliable infrastructure wherever possible, but replace fundamentally flawed lecture coordination systems.

Do not leave the new implementation disconnected from actual gameplay or available only through experimental test scenes.

## 4. Fundamental lecture structure

The complete lecture lifecycle should work as follows:

1. A course and lecture week are selected.
2. The game's trusted weekly course material is retrieved.
3. The AI generates an ordered curriculum of required segments.
4. The curriculum is validated and accepted.
5. The first segment begins.
6. A minisegment is randomly selected.
7. The teacher performs the minisegment.
8. The system checks which parts of the current segment remain untaught.
9. If necessary, another minisegment is randomly selected.
10. This continues until the segment's educational requirements are completed.
11. If additional segments remain, randomly decide whether to perform a class event or begin the next segment immediately.
12. If a class event occurs, complete it and then begin the next curriculum segment.
13. Repeat until every curriculum segment is completed.
14. Generate and validate the final assessment.
15. Distribute the assessment to all participating students.
16. Give students approximately 20 minutes to complete it.
17. Mark the assessments, return them, and complete the class.

There must be no fixed lecture duration, predetermined number of slides, predetermined number of minisegments, or mandatory sequence of teaching actions.

The lecture ends when the required material has actually been taught.

## 5. Permanent project configuration and AI efficiency

This is an extremely important architectural requirement.

Do not use the AI to repeatedly generate information that could simply be created once during development and permanently included in the project.

For example, each teacher's minisegment selection probabilities should not be generated by the AI when a lecture begins.

Instead, thoroughly design each teacher's teaching behavior and permanently save the corresponding configurations in the project.

Permanently define or store:

- Teacher-specific minisegment selection weights.
- Teacher-specific class event selection weights.
- Teacher-specific event frequency preferences.
- Teacher-specific custom segment preferences.
- Teacher-specific custom minisegment types.
- Teacher-specific custom class events.
- Teaching style preferences.
- General minisegment definitions.
- General class event definitions.
- Event occurrence limits.
- Selection modifiers.
- Repetition penalties.
- Curriculum source material.
- Known prerequisite relationships.
- Trusted formulas.
- Technical facts.
- Units and mathematical conventions.
- Course learning requirements.
- Mathematical validation rules.
- Assessment grading rules.
- Board drawing primitives.
- Standard electrical component symbols.
- Mathematical notation rendering.
- Presentation layout templates.
- Physical teacher writing and erasing animations.
- Gameplay action implementations.
- Multiplayer synchronization rules.
- Routine classroom behavior.

Where these can already be derived from existing character dossiers, course providers, or game systems, reuse those sources instead of duplicating them.

For existing teachers, design meaningful permanent teaching profiles.

For future generated teachers, use their persistent personality traits to derive appropriate teaching preferences through local algorithms, or generate a persistent teaching profile once when the character is created.

Never regenerate the same character's teaching preferences every lecture.

The permanent configuration defines the possibilities and their relative likelihoods. It must not define a fixed lecture sequence.

Randomness should be performed locally by the game engine using these configurations.

The AI should primarily be responsible for creative or context-dependent content, including:

- Creating the ordered lecture curriculum.
- Generating new explanations.
- Generating analogies and stories.
- Generating context-specific questions.
- Creating teaching examples.
- Producing appropriate whiteboard content.
- Generating actual quiz and assessment questions.
- Responding to student conversations.
- Producing creative variations of supported teaching actions.

Do not make AI requests merely to roll random numbers, select a student, choose a minisegment type, select an event, move a teacher, advance a slide, or check whether a local task has finished.

## 6. Initial curriculum generation

When a lecture week is selected, provide the AI with the material taught during that week.

The supplied information should include:

- Course identity.
- Week identity.
- Weekly subject matter.
- Required learning objectives.
- Trusted educational information.
- Relevant formulas.
- Established prerequisite knowledge.
- Course difficulty.
- Available educational resources.
- Teacher-specific interests and teaching preferences.

The AI must generate a complete curriculum containing exactly what needs to be taught and an appropriate learning order.

The curriculum should break the week's material into relatively small, meaningful segments.

Do not create extremely broad segments that attempt to explain half the week's material at once.

Do not create unnecessarily tiny segments that artificially divide a single simple explanation into many separate topics.

The AI should intelligently determine the appropriate granularity.

### Example curriculum

For a lecture introducing resistors, capacitors, inductors, AC behavior, phase differences, and impedance, the generated curriculum could contain:

1. What is a capacitor?
2. How does a capacitor work?
3. How are capacitors used?
4. What is the purpose of a capacitor?
5. Capacitor formulas.
6. Understanding and applying capacitor formulas.
7. What is an inductor?
8. How does an inductor work?
9. How are inductors used?
10. What is the purpose of an inductor?
11. Inductor formulas.
12. Understanding and applying inductor formulas.
13. Using resistors, capacitors, and inductors in AC.
14. Voltage and current phase differences in individual components.
15. Understanding reactance.
16. Calculating reactance.
17. Understanding impedance.
18. Combining resistance and reactance.
19. Voltage and current phase differences in impedance.
20. Calculating impedance.
21. Solving complete AC circuit problems.

This is only an illustrative curriculum.

Do not hardcode this sequence or require every lecture to contain 21 segments.

The actual curriculum should be generated according to the selected week's material.

### Curriculum requirements

Each generated segment should contain structured information describing:

- Stable segment identifier.
- Segment title.
- Learning objective.
- Required concepts.
- Relevant prerequisite concepts.
- Trusted facts and formulas.
- Educational depth required.
- Completion requirements.
- Suitable teaching capabilities.
- Whether the segment is mandatory or supplementary.
- Relevant teacher-specific considerations, where appropriate.

The AI should not generate a predetermined sequence of minisegments inside these curriculum definitions.

The curriculum specifies WHAT must be taught, not HOW it will be taught.

### Prerequisite knowledge

Do not unnecessarily reteach knowledge established in previous weeks.

For example, if students are expected to understand basic resistors, Ohm's law, voltage, current, and frequency, do not dedicate several mandatory segments to reteaching those concepts.

Brief clarification or reminders may be provided when necessary.

New material must still be introduced in an appropriate order.

### Curriculum validation

Validate that:

- Every required weekly learning objective is represented.
- Concepts appear in an educationally appropriate order.
- Required material has not been omitted.
- Segments do not unnecessarily duplicate each other.
- Unrelated material does not dominate the curriculum.
- The curriculum is supported by the existing course content.
- Formulas and technical facts are accurate.

Maintain trusted course requirements independently of AI output so the AI cannot arbitrarily omit required material.

Once the generated curriculum is accepted, its required segment order remains fixed throughout that lecture.

Different sessions covering the same week may receive different valid curriculum structures, but every session must cover the same required educational material.

## 7. Segments

A segment is one specific educational topic that must be taught during the lecture.

For example:

- What is a capacitor?
- How does a capacitor work?
- Understanding inductive reactance.
- Calculating circuit impedance.
- Understanding quadratic equations.
- Finding the derivative of a function.

Segments are not different activity modes.

There should not be separate lecturing, drawing, questioning, or demonstration variants of a segment selected before the segment begins.

Instead, the segment contains required knowledge, and its actual delivery emerges dynamically through randomly selected minisegments.

For example, the segment “What is a capacitor?” might require explaining:

- That a capacitor is an electrical component.
- That a typical capacitor has two terminals.
- That it stores energy in an electric field.
- That it contains conductive plates separated by an insulating material.

The segment is completed only when its required knowledge has been properly communicated.

The number of minisegments required to accomplish this should vary naturally.

## 8. Randomly selected minisegments

Minisegments are the individual teaching actions performed within a segment.

This is one of the most important requirements of the overhaul.

**Minisegments must be randomly selected one at a time throughout the segment.**

Do not generate a fixed ordered list of minisegments when the segment begins.

Do not implement a mandatory sequence such as:

1. Explanation.
2. Drawing.
3. Question.
4. Worked example.
5. Conclusion.

That would recreate the same predictable lecture structure at a smaller scale.

Instead, after every minisegment completes, the local lecture director should:

1. Examine the remaining required knowledge.
2. Determine which minisegment types are currently appropriate.
3. Calculate their selection weights.
4. Apply personality, context, mood, and repetition modifiers.
5. Randomly select one eligible minisegment.
6. Generate or retrieve the required content.
7. Execute that minisegment.
8. Record what was successfully taught.
9. Determine whether another minisegment is required.

The next minisegment must be selected dynamically based on the actual state of the current segment.

There must be no predetermined minisegment order, count, starting type, or ending type.

## 9. Minisegment types

Create an extensible system supporting numerous teaching actions.

### Verbal explanation

The teacher naturally explains a concept through continuous speech.

The explanation may introduce new information, reinforce existing knowledge, clarify confusion, or connect related concepts.

### Board writing

The teacher writes definitions, terminology, notes, equations, formulas, or calculation steps on the physical classroom board.

### Board drawing

The teacher draws relevant diagrams, graphs, circuit symbols, component illustrations, comparisons, or mathematical figures.

### Board erasing

The teacher erases particular objects, equations, regions, or the entire board when appropriate.

### Open classroom question

The teacher asks the entire class a question and allows students to volunteer an answer.

### Directed student question

The teacher selects a human or NPC student and asks them a relevant question.

The teacher listens to the student's response and provides appropriate feedback.

### Worked example

The teacher demonstrates how to solve a problem, explaining each step and progressively revealing calculations.

### Prediction question

The teacher asks students to predict what will happen before explaining or revealing the answer.

### Analogy

The teacher uses a simple comparison to help explain an unfamiliar concept.

Analogies should reflect the teacher's personality and interests where appropriate.

### Personal story

The teacher relates the current material to a relevant personal experience.

Use the existing character dossier and memory systems to maintain consistency.

### Static presentation

The teacher displays a well-designed slide containing a relevant diagram, explanation, formula, graph, or example.

### Concept comparison

The teacher compares two related concepts and explains their similarities and differences.

### Misconception clarification

The teacher identifies and explains a common misunderstanding.

### Physical demonstration

The teacher uses existing supported equipment or educational demonstration systems where appropriate.

Do not implement the broader advanced NPC equipment interaction overhaul as part of this task.

### Teacher-specific minisegment

A specialized teaching action available to a particular teacher or teaching personality.

### Dynamic procedural animation

Prepare the architecture to support this minisegment type in the future.

Do not overhaul or expand the procedural animation engine during this task.

Minisegments may also combine compatible actions where appropriate. For example, a teacher should be able to explain something while physically drawing it on the board.

## 10. Minisegment selection probabilities

Permanently configure default minisegment weights and teacher-specific preferences in the project.

These are relative selection weights rather than rigid probabilities that must remain unchanged throughout gameplay.

An illustrative balanced teaching profile could contain:

| Minisegment type | Base weight |
|---|---:|
| Verbal explanation | 30 |
| Board drawing | 15 |
| Board writing | 15 |
| Student questioning | 12 |
| Worked example | 10 |
| Static presentation | 5 |
| Analogy | 5 |
| Concept comparison | 3 |
| Prediction question | 3 |
| Custom minisegment | 2 |

These numbers are examples. Design and tune appropriate values for the actual game.

Calculate effective weights using factors such as:

- Permanent teacher preferences.
- Teacher personality.
- Current mood.
- Teaching competence.
- Teaching motivation.
- Current segment.
- Remaining required knowledge.
- Recently selected minisegments.
- Existing board contents.
- Student understanding.
- Recent student questions.
- Available equipment.
- Available participants.
- Current classroom conditions.

Normalize the eligible weights and perform weighted random selection locally.

Do not make an AI request to calculate these weights.

### Randomness safeguards

Maximize randomness without compromising educational quality.

For example:

- A teacher may begin a segment by drawing something instead of speaking.
- A teacher may ask students what they already know.
- A teacher may perform several explanations consecutively.
- A teacher may write an equation before giving a detailed explanation if the necessary concepts have already been established.
- A teacher may use no presentation slides during a particular segment.
- A teacher may use several different drawings in another segment.

Recently selected minisegment types should generally become less likely, but should not always become completely unavailable.

Do not introduce mandatory alternating patterns.

Use eligibility constraints only where necessary.

For example, a calculation requiring unfamiliar formulas should not occur before the relevant mathematical knowledge has been introduced.

Prevent the random system from endlessly selecting activities that do not contribute toward completing the current segment.

As educational requirements remain unmet, increase the relative likelihood of minisegments that can address them.

Use sensible progress safeguards without creating another rigid teaching sequence.

## 11. Example of randomized minisegments

Consider the segment “What is a capacitor?”

One lecture could produce:

1. Verbal explanation of what a capacitor is.
2. Drawing of a capacitor and its electrical symbol.
3. Question directed toward a student.
4. Explanation of the two conductive plates.
5. Board writing of the basic definition.

Another lecture could produce:

1. Open classroom question asking whether anyone recognizes a capacitor.
2. Drawing of its internal structure.
3. Explanation of electrical energy storage.
4. Analogy comparing it to a small rechargeable energy-storage device while explaining its differences from a battery.

Another lecture could produce:

1. Static presentation showing different capacitor types.
2. Personal story about using capacitors.
3. Explanation of their physical construction.
4. Directed student question.
5. Additional explanation based on the student's response.
6. Drawing of the circuit symbol.

All three examples teach the same required material.

Their minisegment types, ordering, quantity, explanations, questions, and duration differ.

Do not implement these as selectable hardcoded sequences. They illustrate the behavior that should naturally emerge from the randomized system.

## 12. Teacher-specific teaching personalities

Every existing teacher must have an individually designed permanent teaching profile.

Inspect all existing character definitions and ensure the teaching profiles are consistent with their intended personalities.

For example:

### Mr Bro

- Energetic and informal explanations.
- Frequent student questions.
- Fitness-related analogies.
- Competitive activities.
- Occasional exercise-related classroom events.
- Practical, understandable explanations.

### Chad

- Business-related examples.
- Entrepreneurial applications.
- Confident and occasionally arrogant explanations.
- Competitive challenges.
- Personal opinions and tangents consistent with his established personality.

### Dr Volts

- Strong preference for scientific demonstrations.
- Detailed board drawings.
- Interesting experiments.
- Enthusiasm for scientific principles.
- Unusual but educational explanations.
- Experimental prediction challenges.

### Stanley

- Greater preference for traditional verbal explanations.
- Personal stories.
- Slower pacing.
- More conventional board writing.
- Fewer energetic activities.
- Occasional rest breaks.

### Brian

- Blunt explanations.
- Frequent direct questions.
- Rapid calculations.
- Greater emphasis on identifying mistakes.
- Impatient responses to avoidable errors.

### Mr Stone

- Structured explanations.
- Formal questioning.
- Frequent mathematical examples.
- Strict classroom activities.
- Challenging practice problems.
- Surprise quizzes.

### Ms Bird Heart

- Patient explanations.
- Understanding checks.
- Encouraging responses.
- Collaborative learning.
- Additional clarification for struggling students.
- Peer tutoring activities.

These are examples, not exhaustive teacher definitions.

The actual configurations must reflect the existing character dossiers.

Avoid making teachers into repetitive caricatures.

For example, Mr Bro should not mention fitness in every explanation, and Chad should not turn every electrical concept into an entrepreneurship lecture.

Personality should influence probabilities and creativity rather than impose repetitive mandatory behavior.

## 13. Teacher-specific custom segments, minisegments, and events

Teachers should be able to possess their own unique content at all three structural levels.

### Custom segments

Optional educational topics associated with a teacher's interests, knowledge, or teaching preferences.

Examples:

- Mr Bro explaining how electrical components are used in gym equipment.
- Chad explaining commercial applications of electronic systems.
- Dr Volts explaining an interesting scientific phenomenon related to the lecture.
- Stanley explaining historical electrical technology.
- Mr Stone explaining professional engineering practices.

Custom segments may be included during initial curriculum generation when appropriate.

They must not replace mandatory curriculum material.

### Custom minisegments

Specialized teaching actions that occur within an ordinary educational segment.

Examples:

- Mr Bro inventing a fitness analogy.
- Chad relating a concept to a business opportunity.
- Dr Volts providing an eccentric scientific explanation.
- Stanley recalling a relevant past experience.
- Brian demonstrating a particularly common calculation mistake.
- Ms Bird Heart helping students reason through a difficult concept collaboratively.

### Custom class events

Entire classroom activities associated with a particular teacher.

Examples:

- Mr Bro telling the class they have been sitting too long and organizing ten laps around the classroom.
- Mr Bro organizing an in-game exercise challenge.
- Chad organizing an entrepreneurial challenge.
- Dr Volts organizing a scientific prediction competition.
- Stanley deciding the class needs a short rest.
- Brian conducting rapid-fire questioning.
- Mr Stone organizing a surprise quiz.
- Ms Bird Heart organizing a peer tutoring exercise.

Implement these as real gameplay activities where supported.

For example, Mr Bro's ten-lap event should have actual participation and lap tracking rather than only producing dialogue about running.

Provide appropriate alternatives or ways to decline physical challenges without softlocking the lecture.

The supported activity implementations, eligibility rules, configurations, and selection weights should be permanently included in the project.

Only generate creative contextual content through AI when necessary.

Allow future teachers and developers to register additional custom segments, minisegments, and events through an extensible interface.

## 14. Class events

Class events are separate from educational segments and minisegments.

They occur between completed curriculum segments.

Their purpose is to make lectures more engaging, varied, interactive, memorable, and entertaining.

Create or improve support for class events such as:

- Kahoot-style classroom quizzes.
- Pop quizzes.
- Group assignments.
- Rapid-fire student questioning.
- Individual challenges.
- Whiteboard competitions.
- Beat-the-teacher challenges.
- Team competitions.
- Find-the-mistake activities.
- Prediction competitions.
- Memory challenges.
- Student presentations.
- Class discussions.
- Peer tutoring.
- Practical challenges.
- Scientific trivia.
- Short breaks.
- Personality-specific activities.

Reuse the existing classroom event infrastructure where appropriate.

Do not unnecessarily recreate functioning multiplayer activity systems.

### Event progression rules

After a curriculum segment finishes, the lecture director randomly chooses between:

- Immediately beginning the next segment.
- Performing one class event.

After a class event finishes, the next curriculum segment must begin.

**Never allow two class events to occur consecutively.**

Do not begin the lecture with an unrelated class event before the first segment.

After the final required curriculum segment, proceed toward the assessment rather than indefinitely selecting optional activities.

### Event eligibility

An event should be selected only if:

- Enough relevant material has been taught.
- Required participants are available.
- Necessary equipment or resources are available.
- The teacher supports or permits the activity.
- The event has not exceeded its occurrence limit.
- The classroom is in an appropriate state.

Kahoot should normally occur no more than once during a lecture.

Other events may occur multiple times where appropriate.

Do not guarantee that every lecture includes Kahoot, a pop quiz, group work, or any other event.

### Event probabilities

Permanently define teacher-specific event probabilities and preferences.

The chance of performing an event may increase as more segments are completed without an event.

For example, an illustrative default progression might be:

| Segments completed since previous event | Event probability |
|---|---:|
| 1 | 10% |
| 2 | 20% |
| 3 | 35% |
| 4 | 50% |
| 5 or more | 65% |

These values should be tuned appropriately and modified by teacher personality and classroom context.

Do not implement guaranteed events after a particular number of segments.

An energetic teacher may organize events frequently, while a traditional teacher may teach several consecutive segments without any optional activity.

## 15. Educational quality

Every lecture must be exceptionally understandable.

The existing lecture content introduces technical terminology, formulas, and complex calculations too quickly.

The new system must introduce unfamiliar concepts from their fundamentals.

Explain material simply enough that approximately a twelve-year-old could understand the explanation, while gradually reaching the actual college-level technical depth required by the curriculum.

For new concepts, appropriately explain:

- What the concept is.
- Why it exists.
- How it works.
- What its purpose is.
- Where it is used.
- Relevant technical terminology.
- Relationships between quantities.
- Relevant formulas.
- What every variable means.
- Units.
- Where the formulas come from.
- Why the formulas work.
- How to perform calculations.
- Common mistakes.
- Practical applications.

These requirements define educational coverage, not a mandatory minisegment sequence.

Do not force every concept through an identical series of explanations.

### Example: Capacitive reactance

Do not immediately introduce:

Xc = 1 / (2πfC)

First ensure students understand capacitors, capacitance, charging, discharging, alternating current, and frequency.

Explain why a capacitor responds differently depending on how quickly its voltage changes.

Then introduce reactance, its units, its relationship with frequency, and the mathematical origin of the formula.

For appropriate courses, explain how the formula follows from the capacitor current-voltage relationship and sinusoidal behavior.

Provide easy worked examples before progressing toward more complex problems.

Preserve mathematical and scientific accuracy even when simplifying explanations.

Do not present misleading analogies as exact scientific descriptions.

## 16. Continuous teacher narration

Remove the current dependence on fixed narration intervals.

Teachers should continuously teach during verbal minisegments.

Do not have the teacher say one short sentence, randomly walk around, and remain silent until the next scheduled stage.

The next teaching action should be triggered by actual completion of the current action.

Use the existing speech pipeline and improve its integration with the lecture director.

Support:

- Continuous multi-sentence explanations.
- Incremental sentence preparation.
- Overlapping text generation, speech synthesis, and audio playback where supported.
- Natural pauses.
- Speech completion callbacks.
- Accurate playback tracking.
- Consistent individual teacher voices.
- Existing emotional delivery.
- Positional audio.
- Synchronized subtitles and mouth movement.

While the teacher is speaking, upcoming content and speech can be prepared asynchronously within the running game.

Do not generate every possible future teaching action.

Prepare only content that is reasonably likely to be used.

Silence is appropriate when:

- Students are answering questions.
- Students are solving problems.
- The class is deliberately working independently.
- The teacher is listening.
- The teacher is performing an intentional nonverbal action.
- An activity requires quiet thinking time.

Do not allow unnecessary silence caused by the old lecture timer or avoidable AI generation delays.

## 17. Physical whiteboard writing, drawing, and erasing

Completely improve the physical interaction between teachers and classroom boards.

When a teacher writes or draws something, the content must not simply appear instantaneously while the teacher stands elsewhere.

The teacher should physically approach the board and perform an appropriate writing or drawing animation.

### Writing and drawing behavior

1. Determine what needs to be written or drawn.
2. Identify a suitable available area on the board.
3. Convert the content into structured drawing or writing paths.
4. Move the teacher toward the corresponding board region.
5. Orient the teacher toward the board.
6. Animate the teacher's writing arm and marker.
7. Progressively reveal strokes as the marker moves.
8. Complete the writing or drawing.
9. Continue teaching.

Where feasible, use inverse kinematics or appropriate procedural arm targeting to synchronize the marker position with the writing location.

If necessary, divide larger drawings into reachable regions and reposition the teacher naturally.

The teacher must not perform a generic scribbling animation on the left side of the board while content appears on the right.

Support speaking while writing or drawing.

### Supported whiteboard content

- Ordinary text.
- Titles.
- Definitions.
- Equations.
- Fractions.
- Exponents.
- Mathematical symbols.
- Circuit symbols.
- Circuit diagrams.
- Graphs.
- Waveforms.
- Arrows.
- Labels.
- Geometric diagrams.
- Comparisons.
- Step-by-step calculations.
- Simple conceptual illustrations.

Permanently implement reusable drawing primitives, symbol libraries, stroke generation, graph rendering, and mathematical formatting.

The AI should specify what needs to be drawn using structured data.

Do not repeatedly have the AI generate the geometry of standard electrical symbols or basic mathematical notation.

Do not execute arbitrary AI-generated code.

### Erasing

Teachers must be capable of:

- Erasing individual objects.
- Erasing specific equations.
- Erasing selected regions.
- Clearing the entire board.
- Replacing old information.
- Preserving relevant material while removing unrelated content.

Use appropriate physical erasing animations.

Maintain structured board state with stable object identifiers so the teacher can understand and reference what is currently displayed.

Provide suitable automatic layout and spacing so content does not overlap or extend outside the board.

## 18. Static presentation improvements

Retain static presentations as one optional minisegment type.

They must not be the primary structure controlling the lecture.

Teachers should be able to teach an entire segment through speech and whiteboard interactions without necessarily using a presentation slide.

When presentations are used, generate polished educational content with:

- Clear headings.
- Readable typography.
- Clean diagrams.
- Proper mathematical notation.
- Consistent spacing.
- Minimal unnecessary text.
- Appropriate graphs.
- Clearly labeled quantities.
- Progressive calculation reveals.

Permanently implement reusable slide layout templates such as:

- Concept introduction.
- Diagram and explanation.
- Concept comparison.
- Formula and variable definitions.
- Worked example.
- Graph interpretation.
- Practical application.
- Common misconception.

The AI should generate the content supplied to those layouts, not redesign the presentation interface every time.

Avoid dense paragraphs, excessive decoration, overlapping content, tiny text, and complicated formulas without explanations.

Ensure slides remain readable from normal classroom seating positions.

## 19. Student questioning

Teachers should be capable of naturally questioning human and NPC students during appropriate minisegments and class events.

Questions may be directed toward:

- The entire class.
- A randomly selected student.
- A student who raised their hand.
- A student who has not participated recently.
- A student who appears to be struggling.
- An appropriate NPC student.

Student selection should normally be handled locally.

Use personality, participation history, relevant classroom state, and weighted randomness.

Do not make AI requests merely to select a student.

Generate questions relevant to the current educational material.

Allow conceptual questions, calculations, predictions, explanations, and interpretation questions.

Use the existing NPC academic knowledge and personality systems so NPC students answer according to their own knowledge and abilities rather than automatically knowing every correct answer.

Provide appropriate teacher feedback and allow follow-up questions.

A student refusing to answer or failing to respond must not permanently block lecture progression.

## 20. Lecture interruption and resumption

Integrate the existing microphone, direct conversation, and raise-hand systems into the new lecture director.

Do not unnecessarily rewrite the existing voice conversation architecture.

When a student interrupts during a minisegment, preserve:

- Current curriculum segment.
- Required knowledge already covered.
- Current minisegment.
- Current narration position.
- Pending speech.
- Current board contents.
- Unfinished drawing or writing strokes.
- Current teacher animation.
- Presentation state.
- Current activity state.
- Relevant timers.

The teacher should pause appropriately, listen, respond, and allow relevant follow-up conversation.

After the interaction finishes, resume the unfinished teaching action from an appropriate point.

For example, if the teacher was halfway through writing an equation, they should be able to finish writing that equation afterward.

Do not restart the entire segment, skip the remaining explanation, or accidentally select the next class event.

Student questions may influence later minisegment selection.

For example, if a student demonstrates confusion about capacitance, increase the likelihood of a relevant clarification, analogy, or worked example.

The curriculum order itself should remain intact.

Preserve the existing behavior that suspends unattended lectures and terminates them after approximately two minutes without any human students present.

Prevent repeated interruptions from indefinitely softlocking a multiplayer class.

## 21. AI-generated Kahoot and classroom activities

Improve the existing classroom quiz and activity generation systems.

Kahoot questions should be genuinely generated by the AI based on material already taught.

The AI should generate:

- Questions.
- Answer choices.
- Correct answers.
- Plausible incorrect answers.
- Explanations.
- Appropriate difficulty.
- Relevant scenarios.

Validate generated questions before making them available to students.

Numerical answers should be checked independently using the existing mathematical and course validation infrastructure.

Reject ambiguous questions, invalid calculations, contradictory answer choices, or questions requiring untaught knowledge.

The existing multiplayer quiz participation, scoring, timing, leaderboard, and NPC participation infrastructure should be reused where appropriate.

Kahoot and other practice activities should not arbitrarily modify official course grades.

The same principles should apply to generated pop quizzes, group assignments, practice questions, competitions, and other educational activities.

## 22. Lecture completion

Track curriculum progress authoritatively through the game engine.

A segment must not be considered complete simply because:

- A timer expired.
- A certain number of minisegments occurred.
- The teacher finished one sentence.
- The AI claimed that the segment was finished.

Maintain a record of which required concepts were addressed by successfully executed and validated teaching actions.

Do not mark planned, cancelled, or undelivered content as taught.

When all required concepts for the current segment have been covered, complete that segment.

If more segments remain, evaluate class event selection and continue through the ordered curriculum.

After all required segments are completed, conclude the lecture and proceed to assessment generation.

There should be no arbitrary maximum lecture duration that silently skips required educational material.

Implement bounded recovery mechanisms for failures, repetition, and lack of progress without compromising curriculum coverage.

## 23. Final AI-generated assessment

After every curriculum segment has been completed, the AI should generate an assessment covering the material taught during that lecture.

Replace the existing limited AI assessment planning behavior where the model primarily selects a focus and randomization seeds.

The AI should author the actual assessment content.

Generate an appropriate mixture of:

- Conceptual questions.
- Multiple-choice questions.
- Short-answer questions.
- Mathematical calculations.
- Formula application questions.
- Diagram interpretation.
- Practical scenarios.
- Questions requiring explanations.
- Questions connecting multiple learned concepts.

The assessment must reflect:

- The completed curriculum.
- The selected course difficulty.
- Established prerequisite knowledge.
- Relevant mathematical conventions.
- Appropriate educational depth.
- The available completion time.

Do not introduce untaught concepts.

Avoid requiring every individual curriculum detail to appear as a separate question when a question can appropriately assess several related concepts.

### Assessment validation

Independently validate questions and answer keys wherever possible.

Reuse existing course engines, mathematical solvers, circuit calculations, trusted curriculum facts, and grading infrastructure.

Do not accept fabricated numerical answers merely because the AI generated them.

Use structured rubrics for questions that cannot be marked through a straightforward numerical comparison.

Maintain fair and comparable difficulty between generated assessments.

### Assessment distribution

Give all participating human and NPC students an appropriate assessment.

The default lecture assessment duration should be approximately **20 minutes (1,200 seconds)**.

Start the assessment timer only after the assessment has been successfully generated, validated, and made available.

Do not deduct assessment time while waiting for AI generation.

Support early submission.

Use the existing assessment paper and workspace systems wherever appropriate.

### Marking

After submission or expiration:

- Mark the student's answers.
- Calculate the score.
- Award appropriate partial credit.
- Identify incorrect answers.
- Provide explanations and feedback.
- Return the graded assessment.
- Update official course marks through the existing progression system.

Preserve existing course weighting, retake policies, replay rules, gradebook identity, and official assessment restrictions.

Do not allow personality differences or teacher relationships to unfairly affect academic correctness.

The 20-minute default applies to ordinary lecture assessments. Preserve separately configured official exam and laboratory assessment requirements unless a change is explicitly required.

## 24. Maximum lecture variety

The system should maximize legitimate randomness across every available dimension, including:

- Generated curriculum structure.
- Number of segments.
- Optional teacher-specific segments.
- Minisegment selection.
- Minisegment ordering.
- Number of minisegments.
- Explanations.
- Analogies.
- Personal stories.
- Board drawings.
- Board writing.
- Presentation content.
- Worked examples.
- Practice problems.
- Student questions.
- Students selected to answer.
- Class event frequency.
- Class event selection.
- Teacher-specific activities.
- Classroom discussions.
- Lecture duration.
- Final assessment questions.

Repeated lectures covering the same week with the same teacher should still feel noticeably different.

Do not simply select from a small library of predefined lecture sequences.

Do not implement randomness through AI-generated random seeds alone.

Use a genuine local random selection system with permanent configurable weights and contextual modifiers.

Use independently seeded sessions so repeated lectures do not unintentionally produce identical random sequences.

Support reproducible seeds for development and regression testing.

## 25. AI generation, caching, and optimization

Optimize AI usage and latency as aggressively as possible without sacrificing important educational quality.

### Local operations

Handle locally:

- Weighted random selection.
- Teacher preference calculation.
- Event eligibility.
- Repetition penalties.
- Curriculum progression.
- Coverage tracking.
- Participant selection.
- Teacher movement.
- Board layout.
- Stroke animation.
- Mathematical calculations.
- Event scoring.
- Routine NPC behavior.
- Activity completion.
- Interruption management.
- Multiplayer synchronization.

### AI operations

Use AI where creative generation or meaningful reasoning is required.

Combine compatible generation requests where appropriate.

For example, an explanation minisegment may generate its spoken explanation and accompanying board content in the same request.

Cache reusable validated content where appropriate, such as:

- Accurate concept explanations.
- Formula derivations.
- Validated worked examples.
- Diagram descriptions.
- Reusable questions.
- Common misconceptions.
- Appropriate teaching analogies.

Store multiple variations rather than always replaying one cached explanation.

Never cache an entire fixed lecture sequence as the normal teaching experience.

Use curriculum and content versioning to invalidate outdated cached material.

Save runtime-generated content under appropriate Godot `user://` storage locations.

Do not allow the running game to modify tracked repository files or depend on writing to `res://`.

Permanent developer-authored configurations belong in the project. Runtime-generated material belongs in appropriate local user storage.

### Prefetching

Generate upcoming content efficiently where useful.

Prefetching must not secretly recreate a fixed minisegment sequence.

The director must remain capable of dynamically selecting the next minisegment based on the actual current state.

Where appropriate, prepare interchangeable content candidates or prepare content for an already-selected upcoming action.

Reject stale prefetched content when it no longer matches the current context.

### Request management

Prioritize active student conversations and required teaching content over optional background generation.

Implement appropriate:

- Timeouts.
- Request cancellation.
- Bounded retries.
- Request priorities.
- Stale-response rejection.
- AI usage limits.
- Failure recovery.
- Context size limits.
- Structured response validation.

Do not allow one background generation request to unnecessarily block all conversations or classroom activity.

Measure and report actual AI request counts, token consumption where available, generation latency, cache effectiveness, and speech idle gaps.

## 26. Architecture

Implement the system through clean, maintainable, reusable modules.

The architecture should contain appropriate equivalents of:

- Curriculum generator.
- Curriculum validator.
- Permanent teacher teaching profiles.
- Lecture session state.
- Curriculum segment director.
- Minisegment registry.
- Weighted minisegment selector.
- Minisegment content generator.
- Minisegment executor.
- Class event registry.
- Weighted class event selector.
- Class event executor.
- Curriculum coverage tracker.
- Physical teacher board controller.
- Structured presentation controller.
- Lecture interruption manager.
- AI assessment generator.
- Assessment validator.
- Multiplayer state synchronization.

These names are illustrative. Choose appropriate names and architecture based on the existing repository.

Use one shared lecture coordination architecture for both formal classes and room-started classes.

Do not duplicate fundamentally equivalent lecture logic between different entry points.

Use extensible registries so future minisegments, segments, events, teacher capabilities, and procedural animations can be integrated without redesigning the lecture director.

The AI should provide structured content and contextual reasoning.

The engine should execute validated actions and own authoritative gameplay state.

## 27. Classroom UI and experience

Maintain an immersive first-person classroom experience.

Do not introduce unnecessary large floating menus or cluttered dashboards.

During lectures, show only relevant information such as:

- Existing classroom and course information.
- Contextual raise-hand hints.
- Appropriate conversation indicators.
- Teacher subtitles.
- Relevant activity controls.
- Assessment time remaining.

The player should normally observe teaching through the actual teacher, whiteboard, projector, and classroom environment.

Keep curriculum tracking, AI request diagnostics, weighted selection details, and internal state information in optional development diagnostics.

Ensure all UI is visually consistent with the game.

Inspect actual rendered interfaces and verify readability at different resolutions.

## 28. Multiplayer authority

The host must own authoritative:

- Curriculum.
- Segment progression.
- Minisegment selection.
- Class event selection.
- Curriculum coverage.
- Board contents.
- Teacher writing and drawing actions.
- Teacher speech state.
- Presentation state.
- Classroom activities.
- Student participation.
- Assessment generation.
- Assessment timers.
- Academic marks.

Synchronize relevant state efficiently to clients.

Clients should render and animate locally where appropriate rather than receiving unnecessary per-frame data.

Support late joining, reconnecting, class termination, student departure, and interrupted activities.

Reject stale actions and AI responses belonging to previous classes, segments, conversations, or activities.

Do not expose assessment answer keys to clients before appropriate disclosure.

Do not allow untrusted player input or AI-generated content to execute unauthorized gameplay actions.

## 29. Preserve existing functionality

Do not break:

- Character personalities and dossiers.
- Character voices.
- Persistent character memories.
- NPC student persistence.
- Existing microphone interaction.
- NPC conversations.
- Existing classroom participation.
- Character navigation.
- Course progression.
- Gradebook calculations.
- Existing laboratory equipment.
- Circuit simulation.
- Player inventory.
- Paper workspaces.
- Existing procedural animation functionality.
- Multiplayer networking.
- Existing classroom discipline.
- Freeplay functionality.
- Existing exam and laboratory workflows.

Avoid unrelated changes unless a confirmed dependency requires correction.

The advanced world-interactive NPC and procedural animation overhauls will be separate tasks.

## 30. Comprehensive testing

Do not consider the implementation complete without thoroughly testing actual integrated gameplay paths.

### Curriculum testing

Verify that:

- Every implemented lecture course and week can generate a valid curriculum.
- Required material is not omitted.
- Concepts are ordered appropriately.
- Established prerequisites are not unnecessarily retaught.
- Invalid curricula are rejected or repaired.
- Different sessions can generate different valid curriculum structures.

### Randomness testing

Run large numbers of seeded simulated lectures.

Verify that:

- Repeated lectures have meaningfully different minisegment sequences.
- Minisegments are genuinely selected dynamically.
- There is no hidden predetermined minisegment pattern.
- Segment duration varies naturally.
- Minisegment counts vary.
- Different teachers have measurably different activity distributions.
- Teacher-specific content is selected appropriately.
- Class events never occur consecutively.
- Kahoot occurrence limits are respected.
- Required curriculum segments are never skipped.
- Optional activities cannot indefinitely prevent progress.
- The lecture eventually completes.

Inspect actual statistical selection frequencies and compare them with configured weights.

Do not rely solely on a few manually chosen examples.

### Permanent configuration testing

Verify that:

- Existing teachers have valid persistent teaching profiles.
- Selection weights are not repeatedly generated by AI.
- Routine selection decisions do not create API requests.
- Static symbols and presentation layouts are reused.
- Runtime-generated content does not modify project source files.
- Runtime persistence works correctly in exported games.

### Teaching quality testing

Inspect generated lectures from multiple courses, weeks, and teachers.

Verify that:

- Explanations begin from appropriate fundamentals.
- Technical terminology is introduced clearly.
- Formula variables and units are explained.
- Formula origins are explained where appropriate.
- Worked examples are mathematically correct.
- Explanations are genuinely understandable.
- Teachers do not merely read dense slide content.
- Different teaching personalities remain recognizable.

### Narration testing

Verify that:

- Teachers speak continuously during explanation minisegments.
- There are no unnecessary fixed narration pauses.
- Speech completion triggers progression appropriately.
- Existing voices remain correct.
- Subtitles and mouth animations remain synchronized.
- Speech preparation does not unnecessarily block gameplay.
- Provider failures do not permanently freeze lectures.

### Whiteboard testing

Verify through actual rendered gameplay that:

- Teachers approach the correct board region.
- Teacher marker movement matches the writing location.
- Writing appears progressively.
- Drawing works.
- Mathematical notation renders correctly.
- Circuit symbols render correctly.
- Teachers can erase individual objects and regions.
- Teachers can speak while writing.
- Board contents do not overlap.
- Interruptions preserve unfinished drawings.
- Teachers resume interrupted writing correctly.
- Host and clients see consistent board state.

### Event testing

Test every supported event and teacher-specific activity.

Verify:

- Eligibility.
- Participant selection.
- Question generation.
- Timers.
- Scoring.
- NPC participation.
- Human participation.
- Event completion.
- Cancellation and recovery.
- Correct return to the next curriculum segment.

### Interruption testing

Test interruptions during:

- Verbal explanations.
- Board writing.
- Board drawing.
- Board erasing.
- Student questioning.
- Worked examples.
- Presentations.
- Class events.

Verify that no required content is accidentally skipped and that teachers resume the correct action.

Test multiple simultaneous student questions, microphone interactions, raised hands, direct conversations, disconnects, and unattended lectures.

### Assessment testing

Verify that:

- Assessments begin only after curriculum completion.
- The AI authors actual assessment content.
- Questions are relevant and solvable.
- Answer keys are valid.
- Ordinary lecture assessments default to 20 minutes.
- Assessment timers begin only after distribution.
- Human and NPC submissions work.
- Marking is correct.
- Gradebook progression remains correct.
- Official exams and laboratory assessments are not unintentionally changed.
- Disconnections and API failures recover safely.

### Performance testing

Measure:

- AI requests per lecture.
- AI requests per minisegment.
- Token consumption.
- Time to begin teaching.
- Minisegment transition latency.
- Speech gaps.
- Assessment generation latency.
- CPU usage.
- Memory usage.
- Frame rate.
- Multiplayer bandwidth.

Compare against the previous implementation where practical.

Optimize confirmed bottlenecks.

### Integration testing

Use actual native Godot tests, realistic simulations, automated regression tests, and multiplayer testing where available.

Test both formal and room-started classes.

Use mocked AI providers for repeatable tests and actual provider testing where credentials and environment permit.

Clearly distinguish mocked verification from actual AI and gameplay verification.

## 31. Development requirements

Implement this overhaul comprehensively.

Do not consider it complete if:

- The lecture still advances through a fixed timer.
- The curriculum still consists of six predetermined stages.
- Minisegments follow a predetermined order.
- Randomness only changes dialogue wording.
- Different teachers use identical probability configurations.
- AI requests are wasted regenerating permanent configuration.
- Teachers do not physically write or draw on the board.
- Class events are disconnected from lecture progression.
- Required concepts can be skipped.
- Students cannot interrupt and resume lectures correctly.
- Assessments still only use AI-selected randomization seeds.
- Features work only in isolated tests rather than actual gameplay.

Inspect relevant dependencies deeply.

Reuse functioning systems.

Fix confirmed issues within the requested scope.

Run targeted tests during development, followed by comprehensive regression testing.

Work efficiently without sacrificing correctness, educational quality, or implementation completeness.

Use a dedicated development branch and publish coherent intermediate commits to preserve progress.

Verify every pushed checkpoint.

Use the latest `windows-launcher` branch as the implementation baseline, preserving unrelated changes.

Do not force-push or publish credentials or private runtime data.

Merge into `windows-launcher` only after appropriate verification and when authorized to complete the merge.

## 32. Final acceptance criteria

The completed lecture system should behave like an actual teacher dynamically teaching an organized curriculum.

The AI generates the required learning segments at the beginning of class.

The segments are taught in their generated educational order.

Within every segment, the teacher dynamically performs randomly selected minisegments until the required knowledge has been taught.

Between segments, personality-dependent randomness determines whether a class event occurs.

After an event, the next segment begins.

Teachers have their own permanently configured teaching preferences, custom segments, custom minisegments, and custom events.

Teachers physically write, draw, and erase relevant material on classroom boards.

Teachers explain unfamiliar concepts exceptionally simply before progressing toward technical formulas and calculations.

Students can ask questions without destroying lecture progress.

Repeated lectures feel substantially different, even when attending the same week with the same teacher.

The lecture concludes when its curriculum is completed, rather than when an arbitrary timer expires.

An AI-generated, validated assessment is then distributed, with approximately 20 minutes for completion.

The entire system should achieve the maximum possible variety while remaining educationally accurate, reliable, performant, immersive, and efficient in AI usage.

At completion, provide a detailed report covering:

- Implemented functionality.
- Architectural changes.
- Replaced legacy systems.
- Permanent teacher configurations.
- Supported minisegments and class events.
- Teacher-specific activities.
- Randomness verification.
- Educational quality verification.
- AI efficiency improvements.
- Native gameplay and multiplayer testing.
- Performance measurements.
- Commit hashes and branch information.
- Remaining issues or limitations.

Do not claim the overhaul is complete if significant requested functionality remains unimplemented, disconnected, or fundamentally unverified.