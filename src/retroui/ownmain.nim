## (0.99.48) `retrokit tiny`: the program's own `main`, in place of Nim's (`--noMain`). Nim's ends by
## taking every module's globals apart, one by one, which the system does at once as a process ends --
## and which keeps in the program the code that takes apart what it never made. This one just ends.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

{.used.}

{.emit: """/*TYPESECTION*/
int cmdCount;
char **cmdLine;
extern void NimMain(void);
extern NI nim_program_result;
int main(int argc, char **args) {
  cmdLine = args;
  cmdCount = argc;
  NimMain();
  return (int)nim_program_result;
}
""".}
